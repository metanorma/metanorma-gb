# frozen_string_literal: true

# Loads only what the standalone builders use, not the whole converter stack.
require "asciidoctor"
require "nokogiri"
require "yaml"
require_relative "../../../lib/metanorma/gb/presentation/set2025"
require_relative "../../../lib/metanorma/gb/docx/cover"
require_relative "../../../lib/metanorma/gb/docx/header_footer"
require_relative "../../../lib/metanorma/gb/docx/section_manager"

# Acceptance for metanorma/metanorma-gb#230: the SET 2025 GB/T document has a
# cover section without running head and a body section numbered from 1.
# The fixture document.xml is assembled from the real builders; the full
# render of sections_sample.adoc through the DOCX adapter waits for #228.
# The card specifies this path for the acceptance spec.
RSpec.describe Metanorma::Gb::Docx::SectionManager do # rubocop:disable RSpec/SpecFilePathFormat
  let(:template) { Metanorma::Gb::Presentation::Set2025.template_for("national") }
  let(:namespaces) { { "w" => described_class::WORD_NAMESPACE } }
  let(:docnumber) { sample.attr("docnumber") }
  let(:document) { assemble_document }
  let(:sections) { document.xpath("//w:sectPr", namespaces) }

  def running_head_style
    "标准文件_文件编号"
  end

  def sample
    path = File.expand_path("../../fixtures/set2025/sections_sample.adoc",
                            __dir__)
    Asciidoctor.load_file(path, safe: :safe, parse_header_only: true)
  end

  def docidentifier
    "#{template.prefix} #{docnumber}—#{sample.attr('copyright-year')}"
  end

  def parts
    Metanorma::Gb::Docx::HeaderFooter.new(template.key)
  end

  def assemble_document
    doc = Nokogiri::XML::Builder.new do |xml|
      xml["w"].document("xmlns:w" => namespaces.fetch("w")) do
        xml["w"].body { write_body(xml) }
      end
    end.doc
    apply_sections(doc.at_xpath("//w:body", namespaces))
    doc
  end

  def write_body(xml)
    Metanorma::Gb::Docx::CoverIdentifier.new(template: template)
      .render(xml, docidentifier: docidentifier)
    xml["w"].p { xml["w"].r { xml["w"].t("范围") } }
  end

  def apply_sections(body)
    described_class.new(template.key).apply(body, body.element_children.first)
  end

  def inventory(name)
    path = File.expand_path("../../../data/gb/#{name}.yml", __dir__)
    YAML.safe_load_file(path).fetch("templates").find do |entry|
      entry.fetch("key") == template.key
    end
  end

  def running_head_style_id
    inventory("style_inventory").fetch("styles").find do |style|
      style.fetch("name") == running_head_style &&
        style.fetch("type") == "paragraph"
    end.fetch("id")
  end

  def margins(section)
    section.at_xpath("w:pgMar", namespaces).attribute_nodes
      .to_h { |attribute| [attribute.name, attribute.value] }
  end

  def field_instructions(part)
    Nokogiri::XML(part.xml).xpath("//w:fldSimple/@w:instr", namespaces)
      .map { |instr| instr.value.strip.gsub(/\s+/, " ") }
  end

  def cover_paragraphs
    section_break = document.at_xpath("//w:p[w:pPr/w:sectPr]", namespaces)
    section_break.xpath("preceding-sibling::w:p", namespaces).to_a +
      [section_break]
  end

  it "reads the document number from the sample document" do
    expect(docnumber).to eq("20223")
  end

  it "has exactly two sections, cover then body, with the GB/T margins" do
    expected = inventory("sections").fetch("sections").map do |section|
      section.fetch("pgMar")
    end
    expect(sections.map { |section| margins(section) }).to eq(expected)
  end

  it "closes the cover section in the paragraph properties" do
    expect(sections.map { |section| section.parent.name })
      .to eq(%w[pPr body])
  end

  it "gives the three cover headers no STYLEREF field" do
    headers = parts.cover.fetch("header").values
    expect(headers.map { |header| field_instructions(header) })
      .to eq([[], [], []])
  end

  it "gives the cover headers no document number" do
    texts = parts.cover.fetch("header").values
      .map { |header| Nokogiri::XML(header.xml).text }
    expect(texts).to all(satisfy { |text| !text.include?(docnumber) })
  end

  it "gives the body header a STYLEREF field naming the identifier style" do
    header = parts.body.fetch("header").fetch("default")
    expect(field_instructions(header))
      .to include("STYLEREF #{running_head_style} \\* MERGEFORMAT")
  end

  it "gives the body footer a PAGE field" do
    footer = parts.body.fetch("footer").fetch("default")
    expect(field_instructions(footer)).to include("PAGE \\* MERGEFORMAT")
  end

  it "restarts the body page numbers at 1" do
    start = sections.last.at_xpath("w:pgNumType/@w:start", namespaces)
    expect(start&.value).to eq("1")
  end

  def paragraph_style(paragraph)
    paragraph.at_xpath("w:pPr/w:pStyle/@w:val", namespaces)&.value
  end

  it "puts the identifier paragraph before the first section break" do
    styled = cover_paragraphs.select do |paragraph|
      paragraph_style(paragraph) == running_head_style_id
    end
    expect(styled.map { |p| p.xpath(".//w:t", namespaces).text })
      .to eq([docidentifier])
  end
end
