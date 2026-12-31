# frozen_string_literal: true

require_relative "../../../spec_helper"
require "uniword"
require "metanorma/iso/document"
require_relative "../../../../lib/metanorma/gb/docx/renderers/figure_renderer"

RSpec.describe Metanorma::Gb::Docx::Renderers::FigureRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:context) { Metanorma::Iso::Docx::Context.new }
  let(:image_source) do
    "data:image/png;base64," \
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMC" \
      "AO+aL1sAAAAASUVORK5CYII="
  end
  let(:xml) do
    <<~XML
      <figure id="diagram">
        <name>示意图</name>
        <image src="#{image_source}" alt="Synthetic image"/>
        <fn reference="a"><p>Footnote text</p></fn>
        <note><p>Figure note</p></note>
      </figure>
    XML
  end

  # metanorma-iso dispatches the figure's key list even when it is empty
  # ([]), so the renderer needs a walker to hand it to.
  def no_op_walker
    Class.new { def dispatch(*); end }.new
  end

  def build_renderer
    mapping = Metanorma::Iso::DocxStyleMapping.new(template: :dis)
    resolver = Metanorma::Iso::Docx::StyleResolver.new(mapping, context)
    inline = Metanorma::Iso::Docx::InlineRenderer.new(context, resolver, document)
    image = Metanorma::Iso::Docx::Renderers::ImageRenderer.new(
      resolver: resolver, context: context,
      inline_renderer: inline, walker: no_op_walker
    )
    described_class.new(resolver: resolver, context: context,
                        inline_renderer: inline, walker: no_op_walker,
                        image_renderer: image)
  end

  def render_figure
    model = Metanorma::Document::Components::AncillaryBlocks::FigureBlock
    figure = Lutaml::Model::AdapterScope.with(xml: :nokogiri) { model.from_xml(xml) }
    build_renderer.render(figure, document)
  end

  def output
    ns = Set2025::DocxPackage::NAMESPACES
    Nokogiri::XML(document.model.to_xml).xpath("//w:body/w:p", ns).map do |p|
      [p.at_xpath("w:pPr/w:pStyle/@w:val", ns)&.value,
       p.at_xpath(".//w:drawing", ns) ? :image : p.xpath(".//w:t", ns).text]
    end
  end

  def style_id(name)
    inventory = YAML.safe_load_file("data/gb/style_inventory.yml")
    inventory.fetch("templates").first.fetch("styles")
      .find { |style| style.fetch("name") == name }.fetch("id")
  end

  def body_paragraphs
    [
      [nil, :image],
      [style_id("标准文件_正文图标题"), "示意图"],
      [style_id("标准文件_图表脚注"), "Footnote text"],
      [style_id("图表脚注说明"), "Figure note"],
    ]
  end

  it "renders the body image, caption, footnote and note in order" do
    render_figure
    expect(output).to eq(body_paragraphs)
  end

  it "uses the annex image and caption styles inside an annex" do
    context.with_annex { render_figure }
    expect(output.first(2)).to eq([
                                    [style_id("附录图"), :image],
                                    [style_id("标准文件_附录图标题"), "示意图"],
                                  ])
  end

  context "with Chinese and English names" do
    let(:xml) do
      super().sub("</name>", '</name><name language="en">Diagram</name>')
    end

    it "renders the Chinese caption followed by the English caption" do
      render_figure
      expect(output[1, 2]).to eq([
                                   [style_id("标准文件_正文图标题"), "示意图"],
                                   [style_id("标准文件_正文英文图标题"), "Diagram"],
                                 ])
    end
  end
end
