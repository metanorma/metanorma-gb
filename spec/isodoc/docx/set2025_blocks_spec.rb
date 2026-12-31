# frozen_string_literal: true

require_relative "../../spec_helper"
require "tmpdir"
require "yaml"
require "zip"
require "metanorma/gb/docx/renderers/blocks"
require "metanorma/gb/docx/renderers/clause"
require "metanorma/gb/docx/renderers/figure_renderer"
require "metanorma/gb/docx/renderers/indexsect_renderer"
require "metanorma/gb/docx/renderers/list"
require "metanorma/gb/docx/renderers/table_renderer"
require "metanorma/gb/docx/renderers/term_renderer"

# One sample and one shared builder drive the renderer acceptance checks.
# rubocop:disable-next RSpec/MultipleMemoizedHelpers, RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::Docx::Renderers do
  let(:gb) { described_class }
  let(:iso) { Metanorma::Iso::Docx }
  let(:components) { Metanorma::Document::Components }
  let(:template) { Metanorma::Gb::Presentation::Set2025.template_for }
  let(:namespaces) { Set2025::DocxPackage::NAMESPACES }
  let(:data_dir) { File.expand_path("../../../data/gb", __dir__) }
  let(:constructs) { load_data("style_mapping").fetch("constructs") }
  let(:styles) do
    load_data("style_inventory").fetch("templates")
      .find { |entry| entry.fetch("file") == template.file }.fetch("styles")
  end

  let(:presentation) do
    path = File.expand_path("../../fixtures/set2025_blocks.adoc", __dir__)
    source = File.read(path)
    Dir.mktmpdir("set2025-blocks") do |dir|
      Dir.chdir(dir) do
        semantic = Asciidoctor.convert(source, backend: :gb,
                                               header_footer: true)
        xml = Metanorma::Gb::Presentation::XMLConvert.new({}).convert("blocks",
                                                                 semantic, true)
        Nokogiri::XML(xml, &:strict).remove_namespaces!
      end
    end
  end

  let(:document) do
    builder = Uniword::Builder::DocumentBuilder.new
    model = Uniword::Wordprocessingml
    path = File.join(Metanorma::Gb::Presentation::Set2025::TEMPLATES_DIR, template.file)
    Zip::File.open(path) do |zip|
      builder.model.numbering_configuration = parse(
        model::NumberingConfiguration, zip.read("word/numbering.xml")
      )
      builder.model.styles_configuration = parse(
        model::StylesConfiguration, zip.read("word/styles.xml")
      )
    end
    builder
  end

  let(:context) { iso::Context.new }
  let(:resolver) do
    iso::StyleResolver.new(Metanorma::Iso::DocxStyleMapping.new(template: :dis),
                           context)
  end
  let(:inline) { gb::HeadingInlineRenderer.new(context, resolver, document) }
  let(:renderer_options) do
    walker = iso::Renderers::Walker.new(method(:dispatch))
    { resolver: resolver, context: context, inline_renderer: inline,
      walker: walker }
  end
  let(:blocks) do
    gb::BlocksRenderer.new(document: document, **renderer_options)
  end
  let(:figure) do
    image = iso::Renderers::ImageRenderer.new(**renderer_options)
    gb::FigureRenderer.new(image_renderer: image, **renderer_options)
  end
  let(:document_xml) do
    render_sample
    Nokogiri::XML(document.model.to_xml, &:strict)
  end

  def load_data(name)
    YAML.safe_load_file(File.join(data_dir, "#{name}.yml"))
  end

  def parse(model, xml)
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) { model.from_xml(xml) }
  end

  def dispatch(node, doc) # rubocop:disable Metrics/AbcSize
    case node
    when components::Blocks::NoteBlock
      blocks.render_note(node, doc, clause: :measurement_steps)
    when components::AncillaryBlocks::ExampleBlock
      blocks.render_example(node, doc, clause: :measurement_steps,
                                       numbered: false)
    when components::Lists::OrderedList
      gb::ListRenderer.new(document: doc, **renderer_options).render(node, doc)
    when components::AncillaryBlocks::FigureBlock
      figure.render(node, doc)
    when components::Tables::TableBlock
      gb::TableRenderer.new(**renderer_options).render(node, doc)
    end
  end

  def render_sample
    render_terms
    render_measurement_clause
    index = gb::IndexsectRenderer.new(inline_renderer: inline, context: context)
    index.render(presentation.at_xpath("/metanorma/indexsect"), document)
  end

  def render_terms
    terms = gb::TermRenderer.new(**renderer_options)
    presentation.xpath("/metanorma/sections//term").each do |node|
      terms.render(
        parse(Metanorma::Iso::Document::Terms::IsoTerm, node.to_xml), document
      )
    end
  end

  def render_measurement_clause
    clause = presentation.at_xpath("/metanorma/sections/clause[table]")
    model = Metanorma::Iso::Document::Sections::IsoClauseSection
    gb::ClauseRenderer.new(**renderer_options).render(
      parse(model, clause.to_xml), document
    )
  end

  def style_ids(construct, type)
    styles.filter_map do |style|
      next unless style.fetch("type") == type
      next unless Array(constructs[style.fetch("name")]).include?(construct)

      style.fetch("id")
    end
  end

  def matching_paragraphs(text, scope = "//w:body/w:p")
    document_xml.xpath(scope, namespaces).select do |paragraph|
      text.match?(paragraph.xpath(".//w:t", namespaces).text)
    end
  end

  def paragraph_style(text, scope)
    matching_paragraphs(text, scope).map do |p|
      p.at_xpath("w:pPr/w:pStyle/@w:val", namespaces)&.value
    end
  end

  def expect_paragraph_style(construct, text, scope)
    allowed = style_ids(construct, "paragraph")
    matcher = satisfy("use a paragraph style for #{construct}") do |id|
      allowed.include?(id)
    end
    expect(paragraph_style(text, scope)).to match([matcher])
  end

  def term_source_styles
    source = matching_paragraphs(/\A［来源：/).fetch(0)
    source.xpath("w:r[w:t]", namespaces).map do |run|
      run.at_xpath("w:rPr/w:rStyle/@w:val", namespaces)&.value
    end.uniq
  end

  def expect_index_letter_style
    title = matching_paragraphs(/\A索引\z/).fetch(0)
    id = title.at_xpath(
      "following-sibling::w:p[1]/w:pPr/w:pStyle/@w:val", namespaces
    )&.value
    expect(style_ids("indexsect/letter", "paragraph")).to include(id)
  end

  def expect_table_styles
    expect_paragraph_style("table//p", /\A试样 45\z/, "//w:tbl//w:p")
    expect_paragraph_style("table/footnote", /首次读数。\z/, "//w:tbl//w:p")
    xpath = "//w:tr[w:trPr/w:tblHeader[@w:val='1']]//w:t"
    expect(document_xml.xpath(xpath, namespaces).map(&:text)).to eq(%w[项目 结果])
  end

  def expect_body_styles
    {
      "clause/title[1]" => /\A测量步骤\z/,
      "note[numbered]" => /\A校准仪器。\z/,
      "note[numbered]/p" => /\A检查校准日期。\z/,
      "example" => /\A取三个试样。\z/,
      "ol/li[letter]" => /\A准备试样。\z/,
      "figure/name" => /装置示意图\z/,
      "table/name" => /测量记录\z/,
      "term[1]" => /\A3\.1\z/,
      "indexsect/title" => /\A索引\z/,
      "indexsect/index" => /Calibration/,
    }.each do |construct, text|
      expect_paragraph_style(construct, text, "//w:body/w:p")
    end
  end

  def expect_bilingual_term
    body = document_xml.xpath("//w:body/w:p//w:t", namespaces).text
    expect(body).to include("测量值", "Measurement value")
  end

  it "applies template styles to the constructs", :aggregate_failures do
    expect_body_styles
    expect_table_styles
    expect_index_letter_style
    expect(term_source_styles).to eq(style_ids("term/termsource", "character"))
    expect_bilingual_term
  end
end
