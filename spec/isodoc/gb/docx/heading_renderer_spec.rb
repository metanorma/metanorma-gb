# frozen_string_literal: true

require_relative "../../../spec_helper"
require "uniword"
require "metanorma/iso/document"
require_relative "../../../../lib/metanorma/gb/docx/renderers/clause"

WORD_NS = Set2025::DocxPackage::NAMESPACES

GB_HEADINGS = Metanorma::Gb::Docx::Renderers

ISO_SECTIONS = Metanorma::Iso::Document::Sections

# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::Docx::Renderers::ClauseRenderer do
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:renderer_options) do
    context = Metanorma::Iso::Docx::Context.new
    walker = Metanorma::Iso::Docx::Renderers::Walker.new(method(:dispatch))
    mapping = Metanorma::Iso::DocxStyleMapping.new(template: :dis)
    resolver = Metanorma::Iso::Docx::StyleResolver.new(mapping, context)
    inline = GB_HEADINGS::HeadingInlineRenderer.new(context, resolver, document)
    { resolver: resolver, context: context, inline_renderer: inline,
      walker: walker }
  end
  let(:clause_renderer) { described_class.new(**renderer_options) }

  def dispatch(node, doc)
    clause_renderer.render(node, doc) if node.is_a?(ISO_SECTIONS::IsoClauseSection)
  end

  def parse(model, xml)
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) { model.from_xml(xml) }
  end

  def clause_tree(depth)
    (1..depth).reverse_each.reduce("") do |children, level|
      <<~XML
        <clause id="clause-#{level}">
          <fmt-title><span class="fmt-caption-label"><semx element="autonum">9.#{level}</semx></span><span class="fmt-caption-delim"><tab/></span><semx element="title">Heading <em>#{level}</em></semx></fmt-title>
          #{children}
        </clause>
      XML
    end
  end

  def paragraphs
    Nokogiri::XML(document.model.to_xml).xpath("//w:body/w:p", WORD_NS)
  end

  def properties(paragraph)
    %w[pStyle numPr/numId numPr/ilvl].map do |property|
      path = property.split("/").map { |name| "w:#{name}" }.join("/")
      paragraph.at_xpath("w:pPr/#{path}/@w:val", WORD_NS)&.value
    end
  end

  def content(paragraph)
    paragraph.xpath(".//w:t", WORD_NS).text
  end

  def heading_texts(levels)
    levels.map { |level| "Heading #{level}" }
  end

  def render_annex(xml, language: "zh")
    annex = parse(ISO_SECTIONS::IsoAnnexSection, xml)
    GB_HEADINGS::AnnexRenderer.new(language: language, **renderer_options)
      .render(annex, document)
  end

  # rubocop:disable RSpec/ExampleLength, RSpec/MultipleExpectations
  it "numbers the chapter and five clause levels" do
    clause = parse(ISO_SECTIONS::IsoClauseSection, clause_tree(6))
    clause_renderer.render(clause, document)

    expect(paragraphs.map { |p| properties(p) }).to eq(
      [%w[affc 2 1], %w[affd 2 2], %w[affe 2 3],
       %w[afff 2 4], %w[afff0 2 5], %w[afff1 2 6]],
    )
    expect(paragraphs.map { |p| content(p) }).to eq(heading_texts(1..6))
    expect(paragraphs.xpath(".//w:r[w:rPr/w:i]", WORD_NS).size).to eq(6)
    expect(paragraphs.xpath(".//w:tab", WORD_NS)).to be_empty
  end

  it "numbers the introduction heading and styles its five nested levels" do
    preface = parse(ISO_SECTIONS::IsoPreface, <<~XML)
      <preface><introduction id="intro"><title>引言</title>#{clause_tree(6)}</introduction></preface>
    XML
    GB_HEADINGS::PrefaceRenderer.new(**renderer_options).render(preface,
                                                                document)

    expect(paragraphs.map { |p| properties(p) }).to eq(
      [["a6", "36", "0"], *%w[a7 a8 a9 aa ab].map { |id| [id, nil, nil] },
       [nil, nil, nil]],
    )
    expect(paragraphs.map { |p| content(p) }).to eq(
      ["引言", *heading_texts(1..5), "9.6Heading 6"],
    )
  end

  it "starts annex clause numbering at A.1 and preserves unmapped labels" do
    render_annex(<<~XML)
      <annex id="annex" obligation="normative">
        <title>Annex title</title>
        <fmt-title><strong><span class="fmt-caption-label">附录<semx element="autonum">A</semx></span></strong><br/><span class="fmt-obligation">（规范性）</span><span class="fmt-caption-delim"><br/><br/></span><semx element="title">Annex <em>title</em></semx></fmt-title>
        #{clause_tree(6)}
      </annex>
    XML
    headings = paragraphs.drop(1)
    expect(headings.map { |p| properties(p) }).to eq(
      [%w[aff3 5 0], *%w[afffffffd afffffffff4 aff4 aff5 aff6 aff7 aff8]
        .map { |id| [id, nil, nil] }, [nil, nil, nil]],
    )
    expect(headings.map { |p| content(p) }).to eq(
      ["", "（规范性）", "Annex title", *heading_texts(1..5), "9.6Heading 6"],
    )
    expect(headings.first.at_xpath("w:bookmarkStart/@w:name",
                                   WORD_NS).value).to eq("annex")
  end

  # rubocop:enable RSpec/ExampleLength

  context "with an English annex label" do
    it "omits absent normativity and title paragraphs" do
      render_annex('<annex id="annex"/>', language: "en")

      expect(paragraphs.drop(1).map { |p| properties(p) }).to eq([%w[af0 4 0]])
      expect(content(paragraphs.last)).to be_empty
    end
  end
  # rubocop:enable RSpec/MultipleExpectations
end
