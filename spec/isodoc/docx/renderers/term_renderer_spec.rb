# frozen_string_literal: true

require_relative "../../../spec_helper"
require "uniword"
require "metanorma/iso/document"
require_relative "../../../../lib/metanorma/gb/docx/renderers/term_renderer"

RSpec.describe Metanorma::Gb::Docx::Renderers::TermRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:namespaces) { Set2025::DocxPackage::NAMESPACES }

  let(:paragraphs) { render_terms }

  def build_renderer
    context = Metanorma::Iso::Docx::Context.new
    mapping = Metanorma::Iso::DocxStyleMapping.new(
      config_path: "data/gb/docx/style_mapping.yml",
    )
    resolver = Metanorma::Iso::Docx::StyleResolver.new(mapping, context)
    inline = Metanorma::Iso::Docx::InlineRenderer.new(context, resolver, document)
    described_class.new(resolver: resolver, context: context,
                        inline_renderer: inline, walker: nil)
  end

  def render_terms
    renderer = build_renderer
    %w[3.1 3.2.1 3.2.2.1].each do |label|
      renderer.render(term_fixture(label), document)
    end
    Nokogiri::XML(document.model.to_xml).xpath("//w:body/w:p", namespaces)
  end

  def term_fixture(label)
    source = if label == "3.2.1"
               "<fmt-termsource>［来源：GB/T 1］</fmt-termsource>"
             end
    xml = "<term><fmt-name>#{label}</fmt-name>#{source}</term>"
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) do
      Metanorma::Iso::Document::Terms::IsoTerm.from_xml(xml)
    end
  end

  def inventory_styles
    inventory = YAML.safe_load_file("data/gb/style_inventory.yml")
    file = Metanorma::Gb::Presentation::Set2025.template_for.file
    inventory.fetch("templates")
      .find { |entry| entry.fetch("file") == file }
      .fetch("styles").to_h { |style| style.values_at("id", "name") }
  end

  def style_names(path)
    styles = inventory_styles
    paragraphs.map do |paragraph|
      style = paragraph.at_xpath(path, namespaces)
      styles.fetch(style.value) if style
    end
  end

  it "keeps the source after its term and before the next term" do
    expect(paragraphs.map { |p| p.xpath(".//w:t", namespaces).text })
      .to eq(["3.1", "3.2.1", "［来源：GB/T 1］", "3.2.2.1"])
  end

  it "styles each term depth and uses body text for the source paragraph" do
    expect(style_names("w:pPr/w:pStyle/@w:val"))
      .to eq(%w[标准文件_术语条一 标准文件_术语条二 标准文件_段 标准文件_术语条三])
  end

  it "uses the source character style on the source paragraph's text" do
    expect(style_names("w:r/w:rPr/w:rStyle/@w:val"))
      .to eq([nil, nil, "标准文件_来源", nil])
  end
end
