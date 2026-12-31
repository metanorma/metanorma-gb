# frozen_string_literal: true

require_relative "../../../spec_helper"
require "uniword"
require "metanorma/iso/document"
require "metanorma/gb/docx/renderers/bibliography_renderer"

# The card follows the repository's isodoc spec directory convention.
RSpec.describe Metanorma::Gb::Docx::Renderers::BibliographyRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  let(:labels) { [1, 2] }
  let(:output) { render_entries }
  let(:namespaces) { Set2025::DocxPackage::NAMESPACES }
  let(:paragraphs) { output.xpath("//w:body/w:p", namespaces) }

  def build_renderer(document)
    context = Metanorma::Iso::Docx::Context.new
    mapping = Metanorma::Iso::DocxStyleMapping.new(template: :dis)
    resolver = Metanorma::Iso::Docx::StyleResolver.new(mapping, context)
    inline = Metanorma::Iso::Docx::InlineRenderer.new(context, resolver, document)
    described_class.new(resolver: resolver, context: context,
                        inline_renderer: inline, walker: nil)
  end

  def render_entries
    document = Uniword::Builder::DocumentBuilder.new
    renderer = build_renderer(document)
    labels.each do |number|
      xml = <<~XML
        <bibitem id="ref#{number}">
          <biblio-tag><span class="fmt-autonum">[#{number}]</span><tab/></biblio-tag>
          <formattedref>Reference <em>#{number}</em></formattedref>
        </bibitem>
      XML
      model = Metanorma::Document::Components::BibData::BibliographicItem
      item = Lutaml::Model::AdapterScope.with(xml: :nokogiri) do
        model.from_xml(xml)
      end
      renderer.render(item, document)
    end
    Nokogiri::XML(document.model.to_xml)
  end

  def entry_style_id
    inventory = YAML.safe_load_file("data/gb/style_inventory.yml")
    inventory.fetch("templates").first.fetch("styles").find do |entry|
      entry.fetch("name") == "标准文件_参考文献条目"
    end.fetch("id")
  end

  it "styles both entries with the SET 2025 bibliography entry style" do
    expect(paragraphs.map do |paragraph|
      paragraph.at_xpath("w:pPr/w:pStyle/@w:val", namespaces).value
    end).to eq([entry_style_id] * 2)
  end

  it "renders [1] and [2] in order with the formatted references" do
    expect(paragraphs.map { |p| p.xpath(".//w:t", namespaces).text })
      .to eq(["[1]Reference 1", "[2]Reference 2"])
  end

  it "preserves inline emphasis" do
    expect(output.xpath("//w:r[w:rPr/w:i]/w:t", namespaces).map(&:text))
      .to eq(%w[1 2])
  end

  it "suppresses inherited automatic numbering to avoid duplicate labels" do
    expect(output.xpath("//w:numPr/w:numId/@w:val", namespaces).map(&:value))
      .to eq(%w[0 0])
  end

  context "when presentation numbers do not start at one" do
    let(:labels) { [7, 9] }

    it "preserves the supplied labels without renumbering" do
      expect(paragraphs.map { |p| p.xpath(".//w:t", namespaces).text })
        .to eq(["[7]Reference 7", "[9]Reference 9"])
    end
  end
end
