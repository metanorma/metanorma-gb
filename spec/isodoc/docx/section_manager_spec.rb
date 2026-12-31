# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/metanorma/gb/docx/section_manager"
require_relative "../../../lib/metanorma/gb/presentation/set2025"
require "tmpdir"

# The card specifies this path for the section manager spec.
RSpec.describe Metanorma::Gb::Docx::SectionManager do # rubocop:disable RSpec/SpecFilePathFormat
  let(:namespaces) { Set2025::DocxSections::NAMESPACES }
  let(:inventory) do
    YAML.safe_load_file(File.expand_path("../../../data/gb/sections.yml",
                                         __dir__))
      .fetch("templates")
  end
  let(:body) { document.at_xpath("/w:document/w:body", namespaces) }
  let(:front) { body.at_xpath("w:p[2]", namespaces) }
  let(:document) do
    Nokogiri::XML(<<~XML) { |config| config.strict.nonet }
      <w:document xmlns:w="#{namespaces.fetch('w')}">
        <w:body>
          <w:p><w:r><w:t>国家标准</w:t></w:r></w:p>
          <w:p><w:pPr><w:keepNext/></w:pPr><w:r><w:t>前言</w:t></w:r></w:p>
          <w:p><w:r><w:t>范围</w:t></w:r></w:p>
          <w:sectPr><w:pgNumType w:start="7"/></w:sectPr>
        </w:body>
      </w:document>
    XML
  end

  def read_sections(document)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "sample.docx")
      Zip::OutputStream.open(path) do |zip|
        zip.put_next_entry("word/document.xml")
        zip.write(document.to_xml)
        zip.put_next_entry("word/_rels/document.xml.rels")
        zip.write('<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"/>')
      end
      Set2025::DocxSections.new(path).sections
    end
  end

  def section_properties(section)
    margins = section.fetch("pgMar").transform_keys(&:to_sym)
    have_attributes(
      margins: margins.transform_values(&:to_i),
      page_number_type: section.fetch("pgNumType")&.transform_keys(&:to_sym),
      title_page: !!section.fetch("titlePg"),
      headers: {}, footers: {}
    )
  end

  { "national" => nil, "guidance" => "guidelines" }.each do |key, mandate|
    it "writes the two #{key} sections with the inventory properties" do
      template = Metanorma::Gb::Presentation::Set2025.template_for("national", mandate)
      expected = inventory.find { |entry| entry.fetch("key") == key }
      described_class.new(template.key).apply(body, front)
      properties = expected.fetch("sections").map { |s| section_properties(s) }
      expect(read_sections(document)).to match(properties)
    end
  end

  it "places the continuous break in the last front paragraph",
     :aggregate_failures do
    described_class.new("national").apply(body, front)
    expect(front.xpath("w:pPr/*", namespaces).map(&:name))
      .to eq(%w[keepNext sectPr])
    expect(front.at_xpath("w:pPr/w:sectPr/w:type/@w:val", namespaces)&.value)
      .to eq("continuous")
  end

  it "adds paragraph properties before the front paragraph's runs" do
    front.at_xpath("w:pPr", namespaces).remove
    described_class.new("national").apply(body, front)
    expect(front.element_children.map(&:name)).to eq(%w[pPr r])
  end

  it "places the final section properties after the body content" do
    described_class.new("national").apply(body, front)
    expect(body.element_children.map(&:name)).to eq(%w[p p p sectPr])
  end
end
