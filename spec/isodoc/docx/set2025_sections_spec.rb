# frozen_string_literal: true

# rubocop:disable RSpec/MultipleMemoizedHelpers, RSpec/MultipleExpectations, RSpec/InstanceVariable, Metrics/AbcSize, RSpec/ExampleLength, Layout/LineLength, Performance/CollectionLiteralInLoop

require_relative "../../spec_helper"
require "isodoc/gb/docx/section_manager"
require "isodoc/gb/docx/cover"
require "isodoc/gb/set2025"
require "tmpdir"

# Acceptance spec for metanorma-gb#230. No GB DOCX package writer exists yet,
# so a minimal test double assembles the package from the section manager and
# cover identifier; the header/footer parts it writes follow
# data/gb/sections.yml.
RSpec.describe "SET 2025 DOCX sections" do # rubocop:disable RSpec/DescribeClass
  let(:fixture) do
    File.expand_path("../../fixtures/set2025/sections_sample.adoc", __dir__)
  end
  let(:docidentifier) do
    "GB/T #{File.read(fixture)[/^:docnumber:\s*(\S+)/, 1]}—2026"
  end
  let(:w) { Set2025::DocxSections::WORD_NAMESPACE }
  let(:r) { Set2025::DocxSections::REL_NAMESPACE }
  let(:ns) { Set2025::DocxSections::NAMESPACES }
  let(:template) { IsoDoc::Gb::Set2025.template_for }
  let(:data_dir) { File.expand_path("../../../data/gb", __dir__) }
  let(:golden) do
    YAML.safe_load_file(File.join(data_dir, "sections.yml"))
      .fetch("templates").find { |t| t.fetch("file") == template.file }
      .fetch("sections")
  end
  let(:document) do
    Nokogiri::XML(<<~XML)
      <w:document xmlns:w="#{w}" xmlns:r="#{r}">
        <w:body>
          <w:p><w:r><w:t>国家标准</w:t></w:r></w:p>
          <w:p><w:r><w:t>范围</w:t></w:r></w:p>
          <w:sectPr/>
        </w:body>
      </w:document>
    XML
  end
  let(:body) { document.at_xpath("/w:document/w:body", ns) }
  let(:parts) { {} }
  let(:rels) { [] }

  # Test double for the package writer: one part per golden header/footer,
  # carrying exactly the field instructions the golden records.
  def attach_references(sect, golden_section, kind)
    root = kind == "header" ? "hdr" : "ftr"
    golden_section.fetch("#{kind}s").each do |entry|
      id = "rId#{rels.size + 1}"
      name = "#{kind}#{rels.size + 1}.xml"
      fields = entry.fetch("instructions").map do |i|
        %(<w:fldSimple w:instr="#{i}"><w:r><w:t>x</w:t></w:r></w:fldSimple>)
      end
      parts["word/#{name}"] =
        %(<w:#{root} xmlns:w="#{w}"><w:p>#{fields.join}</w:p></w:#{root}>)
      rels << %(<Relationship Id="#{id}" Type="x" Target="#{name}"/>)
      ref = Nokogiri::XML::Node.new("#{kind}Reference", document)
      ref.namespace = sect.namespace
      ref["w:type"] = entry.fetch("kind")
      ref["r:id"] = id
      sect.prepend_child(ref)
    end
  end

  def add_cover_identifier
    Nokogiri::XML::Builder.with(body) do |xml|
      IsoDoc::Gb::Docx::CoverIdentifier.new(template: template)
        .render(xml, docidentifier: docidentifier)
    end
    identifier = body.element_children.last
    body.at_xpath("w:p[2]", ns).add_next_sibling(identifier)
    identifier
  end

  def build_package(dir)
    identifier = add_cover_identifier
    IsoDoc::Gb::Docx::SectionManager.new(template.key).apply(body, identifier)
    document.xpath("//w:sectPr", ns).zip(golden).each do |sect, expected|
      %w[header footer].each { |k| attach_references(sect, expected, k) }
    end
    write_zip(File.join(dir, "sample.docx"))
  end

  def write_zip(path)
    xmlns = "http://schemas.openxmlformats.org/package/2006/relationships"
    files = { "word/document.xml" => document.to_xml,
              "word/_rels/document.xml.rels" =>
                %(<Relationships xmlns="#{xmlns}">#{rels.join}</Relationships>) }
    Zip::OutputStream.open(path) do |zip|
      files.merge(parts).each do |name, xml|
        zip.put_next_entry(name)
        zip.write(xml)
      end
    end
    path
  end

  around do |example|
    Dir.mktmpdir do |dir|
      @sections = Set2025::DocxSections.new(build_package(dir)).sections
      example.run
    end
  end

  def expected_margins(section)
    section.fetch("pgMar").to_h { |k, v| [k.to_sym, v.to_i] }
  end

  it "has exactly two sections with the template margins" do
    expect(@sections.size).to eq 2
    expect(@sections.map(&:margins)).to eq(golden.map { |s|
      expected_margins(s)
    })
  end

  it "matches the golden title page and page numbering" do
    expect(@sections.map(&:title_page))
      .to eq(golden.map { |s| !!s.fetch("titlePg") })
    expect(@sections.map(&:page_number_type)).to eq(
      golden.map { |s| s.fetch("pgNumType")&.transform_keys(&:to_sym) },
    )
  end

  it "carries no STYLEREF or document number in the cover header parts" do
    headers = @sections.first.headers.values
    expect(headers.flat_map(&:fields).grep(/STYLEREF/)).to be_empty
    expect(headers.map { |p| p.xml.text }.join).not_to include(docidentifier)
  end

  it "has STYLEREF 标准文件_文件编号 in every body header" do
    main = @sections.last
    expect(main.headers).not_to be_empty
    main.headers.each_key do |type|
      expect(main.header_fields(type).join)
        .to match(/STYLEREF\s+标准文件_文件编号/)
    end
  end

  it "numbers the body from page 1 with a PAGE footer" do
    main = @sections.last
    expect(main.page_number_type).to eq(start: "1")
    expect(main.footer_fields.join).to match(/\APAGE\b/)
  end

  it "puts the 标准文件_文件编号 paragraph before the first break" do
    first_break = document.at_xpath("//w:p[w:pPr/w:sectPr]", ns)
    style = YAML.safe_load_file(File.join(data_dir, "style_inventory.yml"))
      .fetch("templates").find { |t| t.fetch("file") == template.file }
      .fetch("styles").find do |s|
        s["name"] == "标准文件_文件编号" && s["type"] == "paragraph"
      end
    ids = document.xpath("//w:p[w:pPr/w:pStyle/@w:val = $id]", ns,
                         { "id" => style.fetch("id") })
    expect(ids.size).to eq 1
    expect(ids.first.xpath("string(.)")).to eq docidentifier
    cover = [first_break, *first_break.xpath("preceding-sibling::w:p", ns)]
    expect(cover).to include(ids.first)
  end
end
# rubocop:enable RSpec/MultipleMemoizedHelpers, RSpec/MultipleExpectations, RSpec/InstanceVariable, Metrics/AbcSize, RSpec/ExampleLength, Layout/LineLength, Performance/CollectionLiteralInLoop
