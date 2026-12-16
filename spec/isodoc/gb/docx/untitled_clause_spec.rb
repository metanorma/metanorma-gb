# frozen_string_literal: true

require_relative "../../../spec_helper"
require "uniword"
require "metanorma/iso/document"
require "isodoc/gb/docx/renderers/clause"
require "isodoc/gb/docx"
require "tmpdir"
require "zip"

# Keep the two numbering paths independent in this untitled clause spec.
# rubocop:disable-next RSpec/SpecFilePathFormat, RSpec/MultipleDescribes
RSpec.describe IsoDoc::Gb::Docx::Renderers::ClauseRenderer do
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:context) { IsoDoc::Iso::Docx::Context.new }
  let(:options) do
    mapping = IsoDoc::Iso::DocxStyleMapping.new(template: :dis)
    resolver = IsoDoc::Iso::Docx::StyleResolver.new(mapping, context)
    inline = IsoDoc::Gb::Docx::Renderers::HeadingInlineRenderer
      .new(context, resolver, document)
    walker = IsoDoc::Iso::Docx::Renderers::Walker.new(method(:dispatch))
    { context: context, resolver: resolver, inline_renderer: inline,
      walker: walker }
  end
  let(:renderer) { described_class.new(**options) }

  def paragraph_renderer
    IsoDoc::Iso::Docx::Renderers::ParagraphRenderer.new(**options)
  end

  def namespaces
    Set2025::DocxPackage::NAMESPACES
  end

  def dispatch(node, doc)
    if node.is_a?(Metanorma::Iso::Document::Sections::IsoClauseSection)
      renderer.render(node, doc)
    elsif node.is_a?(Metanorma::Document::Components::Paragraphs::ParagraphBlock)
      paragraph_renderer.render(node, doc)
    end
  end

  def render_xml(xml)
    section = Lutaml::Model::AdapterScope.with(xml: :nokogiri) do
      Metanorma::Iso::Document::Sections::IsoClauseSection.from_xml(xml)
    end
    renderer.render(section, document)
    Nokogiri::XML(document.model.to_xml).xpath("//w:body/w:p", namespaces)
  end

  def properties(paragraph)
    %w[pStyle numPr/numId numPr/ilvl].map do |property|
      path = property.split("/").map { |name| "w:#{name}" }.join("/")
      paragraph.at_xpath("w:pPr/#{path}/@w:val", namespaces)&.value
    end
  end

  def number_title
    "<fmt-title>" \
      '<span class="fmt-caption-label">' \
      '<semx element="autonum">9.9</semx></span>' \
      '<span class="fmt-caption-delim"><tab/></span></fmt-title>'
  end

  %w[affd affe afff afff0 afff1].each_with_index do |heading_style, index|
    context "with untitled clause level #{index + 1}" do
      let(:level) { index + 1 }

      before { context.section_depth = level - 1 }

      # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
      it "numbers only the first body paragraph and keeps sibling headings" do
        paragraphs = render_xml(<<~XML)
          <clause id="parent"><title>Parent</title>
            <clause id="untitled" untitled="true" inline-header="true">
              #{number_title}<p id="body">Body <em>text</em></p><p>Continuation</p>
            </clause>
            <clause id="titled"><title>Titled sibling</title></clause>
          </clause>
        XML
        # The parent adds a depth, so render these siblings at level + 1.
        expect(properties(paragraphs[1])).to eq(
          ["a#{level - 1}", "15", (level + 1).to_s],
        )
        expect(properties(paragraphs[2])[1..]).to eq([nil, nil])
        expect(properties(paragraphs[3])).to eq(
          [heading_style, "2", (level + 1).to_s],
        )
        expect(paragraphs[1].xpath(".//w:t",
                                   namespaces).text).to eq("Body text")
        expect(paragraphs[1].xpath(".//w:tab", namespaces)).to be_empty
        expect(paragraphs[1].xpath(".//w:r[w:rPr/w:i]",
                                   namespaces).size).to eq(1)
        expect(paragraphs[1].xpath("w:bookmarkStart/@w:name", namespaces)
          .map(&:value)).to include("untitled", "body")
      end
    end
  end

  context "with nested untitled clauses without formatted titles" do
    before { context.section_depth = 1 }

    # rubocop:disable-next RSpec/ExampleLength
    it "assigns each first paragraph its own depth's numbering" do
      paragraphs = render_xml(<<~XML)
        <clause untitled="true"><p>Outer</p>
          <clause untitled="true"><p>Inner</p><p>Continuation</p></clause>
          <p>Outer continuation</p>
        </clause>
      XML
      expect(paragraphs.map { |p| properties(p)[1..] }).to eq(
        [%w[15 2], %w[15 3], [nil, nil], [nil, nil]],
      )
    end
  end

  context "with an explicitly unnumbered clause" do
    before { context.section_depth = 1 }

    it "leaves the body paragraph unnumbered" do
      paragraphs = render_xml(<<~XML)
        <clause id="plain" unnumbered="true"><p>Body</p></clause>
      XML
      expect(properties(paragraphs.first)[1..]).to eq([nil, nil])
    end
  end

  context "without body content" do
    before { context.section_depth = 1 }

    it "retains a numbered paragraph for the clause bookmark" do
      paragraphs = render_xml('<clause id="empty" untitled="true"/>')
      expect(paragraphs.map { |p| properties(p) }).to eq([%w[a0 15 2]])
    end
  end
end

# The adapter inherits ISO's clause renderer, which writes literal numbers.
# The standalone GB renderer above uses SET 2025 paragraph numbering.
# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe IsoDoc::Gb::Docx::Adapter do
  context "with five nested untitled clauses" do
    let(:untitled_chain) do
      # GB clause levels 1–5 follow the chapter (XML depths 2–6).
      (1..5).reverse_each.reduce("") do |children, level|
        <<~XML
          <clause id="untitled-#{level}" untitled="true" inline-header="true">
            <fmt-title depth="#{level + 1}"><span class="fmt-caption-label"><semx element="autonum">1#{'.1' * level}</semx></span><span class="fmt-caption-delim"><tab/></span></fmt-title>
            <p>Body #{level}</p>
            #{children}
          </clause>
        XML
      end
    end
    let(:source) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <bibdata type="standard"><language>en</language></bibdata>
          <sections><clause id="chapter"><title>Titled chapter</title>
            #{untitled_chain}
          </clause></sections>
        </metanorma>
      XML
    end
    let(:docx_xml) do
      Dir.mktmpdir("gb-untitled") do |dir|
        path = File.join(dir, "untitled.docx")
        described_class.new.convert(source, path)
        Zip::File.open(path) do |zip|
          Nokogiri::XML(zip.read("word/document.xml"))
        end
      end
    end

    def untitled_paragraphs
      docx_xml.xpath(
        "//w:body/w:p[w:bookmarkStart[starts-with(@w:name, 'untitled-')]]",
      )
    end

    it "keeps the number and body text at all five levels without a title" do
      texts = untitled_paragraphs.map { |p| p.xpath(".//w:t").text }
      expected = (1..5).map { |level| "1#{'.1' * level}Body #{level}" }
      expect(texts).to eq(expected)
    end

    it "does not add paragraph numbering on top of the literal numbers" do
      expect(untitled_paragraphs.xpath("w:pPr/w:numPr/w:numId[@w:val!='0']"))
        .to be_empty
    end

    it "does not insert separate title paragraphs" do
      body = docx_xml.xpath(
        "//w:p[w:bookmarkStart/@w:name='chapter']/following-sibling::w:p",
      )
      expect(body.reject { |p| p.xpath(".//w:t").text.empty? })
        .to eq(untitled_paragraphs.to_a)
    end

    it "includes the titled chapter in the TOC but no untitled clauses" do
      targets = docx_xml.xpath("//w:hyperlink/@w:anchor")
        .map(&:value)
      expect(targets).to eq([IsoDoc::Iso::Docx::Context.toc_bookmark_name("chapter")])
    end
  end
end
