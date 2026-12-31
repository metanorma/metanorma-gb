# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/metanorma/gb/docx/cover"

# The card specifies this path for the integration spec.
RSpec.describe Metanorma::Gb::Docx::CoverIdentifier do # rubocop:disable RSpec/SpecFilePathFormat
  let(:template) { Metanorma::Gb::Presentation::Set2025.template_for }
  let(:docidentifier) { "GB/T 20223—2026" }
  let(:namespaces) { Set2025::DocxSections::NAMESPACES }
  let(:document) do
    Nokogiri::XML(<<~XML)
      <w:document xmlns:w="#{namespaces.fetch('w')}">
        <w:body>
          <w:p><w:pPr><w:sectPr/></w:pPr></w:p>
          <w:p><w:r><w:t>Scope</w:t></w:r></w:p>
          <w:sectPr/>
        </w:body>
      </w:document>
    XML
  end
  let(:section_break) { document.at_xpath("//w:p[w:pPr/w:sectPr]", namespaces) }

  def template_data(name)
    path = File.expand_path("../../../data/gb/#{name}.yml", __dir__)
    YAML.safe_load_file(path).fetch("templates").find do |entry|
      entry.fetch("file") == template.file
    end
  end

  def running_head_style
    body_section = template_data("sections").fetch("sections").fetch(1)
    body_section.fetch("headers")
      .flat_map { |header| header.fetch("instructions") }
      .filter_map { |instruction| instruction.strip[/\ASTYLEREF\s+(\S+)/, 1] }
      .first
  end

  def identifier_paragraphs
    style = template_data("style_inventory").fetch("styles").find do |entry|
      entry.fetch("name") == running_head_style &&
        entry.fetch("type") == "paragraph"
    end
    document.xpath("//w:p[w:pPr/w:pStyle/@w:val = $id]", namespaces,
                   { "id" => style.fetch("id") })
  end

  before do
    body = section_break.parent
    Nokogiri::XML::Builder.with(body) do |xml|
      described_class.new(template: template)
        .render(xml, docidentifier: docidentifier)
    end
    section_break.add_previous_sibling(body.element_children.last)
  end

  it "uses the style named by STYLEREF solely for the cover identifier" do
    text = identifier_paragraphs.map { |p| p.xpath(".//w:t", namespaces).text }
    expect(text).to eq([docidentifier])
  end

  it "places the styled identifier before the first section break" do
    cover = section_break.xpath("preceding-sibling::w:p", namespaces)
    expect(cover.to_a).to eq(identifier_paragraphs.to_a)
  end
end
