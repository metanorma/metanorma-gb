# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/metanorma/gb/docx/templates"
require "uniword"
require "uri"
require "yaml"

# The golden package spec lives alongside the other SET 2025 DOCX specs.
# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::Docx::Templates do
  let(:path) { described_class.template_path("national") }
  let(:entries) { Zip::File.open(path) { |zip| zip.entries.map(&:name) } }
  let(:document) { Uniword.load(path) }
  let(:body) { read_part("word/document.xml").at_xpath("/w:document/w:body") }

  def read_part(part)
    Zip::File.open(path) { |zip| Nokogiri::XML(zip.read(part)) }
  end

  it "defaults to the national golden", :aggregate_failures do
    expect(described_class.template_path).to eq(path)
    expect(described_class.template_path(nil, nil)).to eq(path)
    expect(described_class.template_path("unknown")).to eq(path)
    expect(described_class.template_path("local"))
      .to eq(File.join(Metanorma::Gb::Presentation::Set2025::TEMPLATES_DIR, "地方标准_DB.dotx"))
  end

  it "routes national standards to the national golden" do
    expect(described_class.template_path("national", "recommended"))
      .to eq(File.expand_path("../../../data/gb/docx/golden.docx", __dir__))
  end

  [
    ["national", "guidelines", "国家标准化指导性技术文件_GB-Z.dotx"],
    ["local", "recommended", "地方标准_DB.dotx"],
    ["sector", "recommended", "行业标准.dotx"],
    ["enterprise", "recommended", "企业标准_Q.dotx"],
    ["group", "recommended", "团体标准_T.dotx"],
  ].each do |scope, mandate, filename|
    it "routes #{scope} #{mandate} to its packaged template" do
      expect(described_class.template_path(scope, mandate))
        .to eq(File.join(Metanorma::Gb::Presentation::Set2025::TEMPLATES_DIR, filename))
    end
  end

  it "loads both sections with Uniword", :aggregate_failures do
    expect(document.body.paragraphs.size).to eq(1)
    expect(document.body.paragraphs.first.properties.section_properties)
      .to be_a(Uniword::Wordprocessingml::SectionProperties)
    expect(document.body.section_properties)
      .to be_a(Uniword::Wordprocessingml::SectionProperties)
  end

  it "keeps only the empty section break and final section properties",
     :aggregate_failures do
    expect(body.element_children.map(&:name)).to eq(%w[p sectPr])
    expect(body.at_xpath("w:p").element_children.map(&:name)).to eq(%w[pPr])
    expect(body.at_xpath("w:p/w:pPr").element_children.map(&:name))
      .to eq(%w[sectPr])
    expect(body.text.strip).to be_empty
  end

  def referenced_parts(section)
    relationships = read_part("word/_rels/document.xml.rels").root
      .element_children.to_h { |entry| [entry["Id"], entry["Target"]] }
    section.xpath("w:headerReference | w:footerReference").map do |ref|
      target = relationships.fetch(ref.at_xpath("@r:id").value)
      URI.join("file:///word/document.xml", target).path.delete_prefix("/")
    end
  end

  it "resolves each section's page furniture", :aggregate_failures do
    body.xpath(".//w:sectPr").each do |section|
      parts = referenced_parts(section)
      expect(parts).to include(%r{^word/header}, %r{^word/footer})
      expect(entries).to include(*parts)
    end
  end

  it "resolves every mapped construct to a named style" do
    mapping = YAML.safe_load_file(File.expand_path("../style_mapping.yml",
                                                   File.dirname(path)))
    names = document.styles_configuration.styles.map { |style| style.name&.val }
    expect(names).to include(*mapping.fetch("constructs").keys)
  end
end
