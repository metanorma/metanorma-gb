# frozen_string_literal: true

# rubocop:disable RSpec/MultipleMemoizedHelpers, RSpec/MultipleExpectations, RSpec/ExampleLength, Layout/LineLength

require_relative "../../spec_helper"
require "isodoc/gb/docx/section_manager"
require "isodoc/gb/docx/cover"
require "isodoc/gb/set2025"

# Fixture assembly for metanorma-gb#230 using the real SectionManager and
# CoverIdentifier. This does not produce a DOCX package.
# Header/footer acceptance waits for the re-land of #281 (header/footer builders), reverted by #295 (dc02b87).
# Finish blank cover header, body STYLEREF and PAGE footer checks on those real
# builders, with no doubles, when they return.
RSpec.describe "SET 2025 DOCX sections" do # rubocop:disable RSpec/DescribeClass
  let(:fixture) do
    File.expand_path("../../fixtures/set2025/sections_sample.adoc", __dir__)
  end
  let(:docidentifier) do
    "GB/T #{File.read(fixture)[/^:docnumber:\s*(\S+)/, 1]}—2026"
  end
  let(:w) { Set2025::DocxSections::WORD_NAMESPACE }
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
      <w:document xmlns:w="#{w}">
        <w:body>
          <w:p><w:r><w:t>国家标准</w:t></w:r></w:p>
          <w:p><w:r><w:t>范围</w:t></w:r></w:p>
          <w:sectPr/>
        </w:body>
      </w:document>
    XML
  end
  let(:body) { document.at_xpath("/w:document/w:body", ns) }
  let(:sections) { document.xpath("//w:sectPr", ns) }

  def add_cover_identifier
    scope = body.at_xpath("w:p[2]", ns)
    Nokogiri::XML::Builder.with(body) do |xml|
      IsoDoc::Gb::Docx::CoverIdentifier.new(template: template)
        .render(xml, docidentifier: docidentifier)
    end
    identifier = body.element_children.last
    scope.add_previous_sibling(identifier)
    identifier
  end

  before do
    identifier = add_cover_identifier
    IsoDoc::Gb::Docx::SectionManager.new(template.key).apply(body, identifier)
  end

  def section_attributes(section, name)
    section.at_xpath("w:#{name}", ns)&.attribute_nodes&.to_h do |attribute|
      [attribute.name.to_sym, attribute.value]
    end
  end

  def expected_margins(section)
    section.fetch("pgMar").to_h { |k, v| [k.to_sym, v.to_i] }
  end

  it "leaves header/footer references absent until real builders are available" do
    expect(document.xpath("//w:headerReference | //w:footerReference", ns))
      .to be_empty
  end

  it "has exactly two sections with the template margins" do
    expect(sections.size).to eq 2
    margins = sections.map { |s| section_attributes(s, "pgMar").transform_values(&:to_i) }
    expect(margins).to eq(golden.map { |s|
      expected_margins(s)
    })
  end

  it "matches the golden title page and page numbering" do
    expect(sections.map { |s| !s.at_xpath("w:titlePg", ns).nil? })
      .to eq(golden.map { |s| !!s.fetch("titlePg") })
    expect(sections.map { |s| section_attributes(s, "pgNumType") }).to eq(
      golden.map { |s| s.fetch("pgNumType")&.transform_keys(&:to_sym) },
    )
  end

  it "numbers the body from page 1" do
    expect(section_attributes(sections.last, "pgNumType")).to eq(start: "1")
  end

  it "keeps the Scope clause in the body after the cover break" do
    cover_break = body.at_xpath("w:p[w:pPr/w:sectPr]", ns)
    cover = [*cover_break.xpath("preceding-sibling::w:p", ns), cover_break]
    body_paragraphs = cover_break.xpath("following-sibling::w:p", ns)

    expect([cover.map(&:text), body_paragraphs.map(&:text)])
      .to eq([["国家标准", docidentifier], ["范围"]])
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
# rubocop:enable RSpec/MultipleMemoizedHelpers, RSpec/MultipleExpectations, RSpec/ExampleLength, Layout/LineLength
