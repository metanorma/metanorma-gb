# frozen_string_literal: true

require_relative "../../../spec_helper"
require "uniword"
require "metanorma/gb/docx/renderers/example_renderer"

RSpec.describe Metanorma::Gb::Docx::Renderers do # rubocop:disable RSpec/SpecFilePathFormat
  def namespaces
    Set2025::DocxPackage::NAMESPACES
  end
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:template) { Metanorma::Gb::Presentation::Set2025.template_for }
  let(:styles) do
    inventory = YAML.safe_load_file("data/gb/style_inventory.yml")
    inventory.fetch("templates").find do |entry|
      entry.fetch("file") == template.file
    end
      .fetch("styles").to_h { |style| style.values_at("name", "id") }
  end

  let(:renderer_args) do
    iso = Metanorma::Iso::Docx
    context = iso::Context.new
    mapping = Metanorma::Iso::DocxStyleMapping.new(template: :dis)
    resolver = iso::StyleResolver.new(mapping, context)
    inline = iso::InlineRenderer.new(context, resolver, document)
    { context: context, resolver: resolver, inline_renderer: inline }
  end
  let(:walker) do
    paragraph = Metanorma::Iso::Docx::Renderers::ParagraphRenderer
      .new(**renderer_args, walker: nil)
    Struct.new(:renderer) do
      def dispatch(node, doc)
        renderer.render(node, doc)
      end
    end.new(paragraph)
  end

  def presentation_block(kind, label)
    components = Metanorma::Document::Components
    model = if kind == "note"
              components::Blocks::NoteBlock
            else
              components::AncillaryBlocks::ExampleBlock
            end
    xml = <<~XML
      <#{kind} autonum="#{label[/\d+/]}">
        <fmt-name>#{label}<tab/></fmt-name>
        <p>First</p><p>Second</p>
      </#{kind}>
    XML
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) { model.from_xml(xml) }
  end

  def render_blocks(kind, labels)
    renderer = described_class.const_get("#{kind.capitalize}Renderer")
      .new(**renderer_args, walker: walker, template: template)
    labels.each do |label|
      renderer.render(presentation_block(kind, label), document)
    end
  end

  def rendered_paragraphs
    output = Nokogiri::XML(document.model.to_xml)
    output.xpath("//w:body/w:p", namespaces).map do |p|
      [p.xpath(".//w:t", namespaces).text,
       p.xpath("string(w:pPr/w:pStyle/@w:val)", namespaces),
       p.xpath("string(w:pPr/w:numPr/w:numId/@w:val)", namespaces)]
    end
  end

  def expected_paragraphs(cases)
    cases.flat_map do |label, lead, continuation|
      [["#{label}First", styles.fetch(lead), "0"],
       ["Second", styles.fetch(continuation), ""]]
    end
  end

  {
    "note" => [
      ["注：", "标准文件_注：", "注:后续"],
      ["注1：", "标准文件_注×：", "注×:后续"],
      ["注2：", "标准文件_注×：", "注×:后续"],
      ["NOTE:", "标准文件_英文注：", "注:后续"],
      ["NOTE 1:", "标准文件_英文注×：", "注×:后续"],
    ],
    "example" => [
      ["示例：", "标准文件_示例：", "标准文件_示例后续"],
      ["示例1：", "标准文件_示例×：", "标准文件_示例X后"],
      ["示例2：", "标准文件_示例×：", "标准文件_示例X后"],
      ["EXAMPLE:", "标准文件_示例：", "标准文件_示例后续"],
    ],
  }.each do |kind, cases|
    it "preserves #{kind} labels and styles each paragraph in order" do
      render_blocks(kind, cases.map(&:first))
      expect(rendered_paragraphs).to eq(expected_paragraphs(cases))
    end
  end
end
