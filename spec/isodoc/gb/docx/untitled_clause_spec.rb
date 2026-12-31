# frozen_string_literal: true

require_relative "../../../spec_helper"
require "uniword"
require "metanorma/iso/document"
require_relative "../../../../lib/metanorma/gb/docx/renderers/clause"
require_relative "../../../../lib/metanorma/gb/docx"
require "tmpdir"
require "zip"

# Keep the two numbering paths independent in this untitled clause spec.
# rubocop:disable-next RSpec/SpecFilePathFormat, RSpec/MultipleDescribes
RSpec.describe Metanorma::Gb::Docx::Renderers::ClauseRenderer do
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:context) { Metanorma::Iso::Docx::Context.new }
  let(:options) do
    mapping = Metanorma::Iso::DocxStyleMapping.new(template: :dis)
    resolver = Metanorma::Iso::Docx::StyleResolver.new(mapping, context)
    inline = Metanorma::Gb::Docx::Renderers::HeadingInlineRenderer
      .new(context, resolver, document)
    walker = Metanorma::Iso::Docx::Renderers::Walker.new(method(:dispatch))
    { context: context, resolver: resolver, inline_renderer: inline,
      walker: walker }
  end
  let(:renderer) { described_class.new(**options) }

  def paragraph_renderer
    Metanorma::Iso::Docx::Renderers::ParagraphRenderer.new(**options)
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

# Exercise the registered GB renderers through saved Word packages.
# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::Docx::Adapter do
  def template_numbering_ids(key)
    %w[national enterprise].include?(key) ? %w[2 15] : %w[29 31]
  end

  def read_package(path)
    Zip::File.open(path) do |zip|
      %w[document numbering].to_h do |part|
        [part, Nokogiri::XML(zip.read("word/#{part}.xml"))]
      end
    end
  end

  def numbering_properties(paragraph)
    %w[pStyle numPr/numId numPr/ilvl].map do |property|
      path = property.split("/").map { |name| "w:#{name}" }.join("/")
      paragraph.at_xpath("w:pPr/#{path}/@w:val")&.value
    end
  end

  def numbering_text(num_id, level)
    numbering = package.fetch("numbering")
    abstract = numbering.at_xpath(
      "//w:num[@w:numId='#{num_id}']/w:abstractNumId/@w:val",
    ).value
    numbering.at_xpath(
      "//w:abstractNum[@w:abstractNumId='#{abstract}']/" \
      "w:lvl[@w:ilvl='#{level}']/w:lvlText/@w:val",
    ).value
  end

  context "with numbered and unnumbered titled siblings" do
    let(:source) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <bibdata type="standard"><language>en</language></bibdata>
          <sections><clause id="c1"><title>One</title>
            <clause id="c11"><title>Numbered</title><p>Text</p></clause>
            <clause id="u0" unnumbered="true"><title>Unn</title><p>z</p></clause>
          </clause></sections>
        </metanorma>
      XML
    end
    let(:document) do
      Dir.mktmpdir("gb-headings") do |dir|
        path = File.join(dir, "siblings.docx")
        described_class.new.convert(source, path)
        read_package(path).fetch("document")
      end
    end

    def heading(id)
      document.at_xpath("//w:p[w:bookmarkStart/@w:name='#{id}']")
    end

    it "omits numPr only for the unnumbered heading", :aggregate_failures do
      plain = heading("u0")
      expect(numbering_properties(heading("c11"))).to eq(%w[affd 2 2])
      expect(plain.xpath("w:pPr/w:numPr")).to be_empty
      expect(plain.xpath("w:pPr/w:pStyle/@w:val | .//w:t").map(&:text))
        .to eq(%w[affd Unn])
    end
  end

  Metanorma::Gb::Presentation::Set2025::TEMPLATES.each do |template|
    context "with five nested untitled clauses in #{template.key}" do
      let(:numbering_ids) { template_numbering_ids(template.key) }
      let(:untitled_chain) do
        # GB clause levels 1–5 follow the chapter (XML depths 2–6).
        (1..5).reverse_each.reduce("") do |children, level|
          <<~XML
            <clause id="untitled-#{level}" untitled="true" inline-header="true">
              <fmt-title depth="#{level + 1}"><span class="fmt-caption-label"><semx element="autonum">1#{'.1' * level}</semx></span><span class="fmt-caption-delim"><tab/></span></fmt-title>
              <p id="body-#{level}">Body <em>#{level}</em></p><p>Continuation #{level}</p>
              #{children}
            </clause>
          XML
        end
      end
      let(:source) do
        <<~XML
          <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
            <bibdata type="standard"><language>en</language></bibdata>
            <sections><clause id="chapter"><fmt-title><span class="fmt-caption-label"><semx element="autonum">1</semx></span><span class="fmt-caption-delim"><tab/></span><semx element="title">Titled chapter</semx></fmt-title>
              #{untitled_chain}
            </clause></sections>
          </metanorma>
        XML
      end
      let(:package) do
        Dir.mktmpdir("gb-untitled") do |dir|
          path = File.join(dir, "untitled.docx")
          template_path = Metanorma::Gb::Docx::Templates.template_path(
            template.gbscope, template.gbmandate
          )
          described_class.new(template_path: template_path).convert(source,
                                                                    path)
          read_package(path)
        end
      end

      let(:docx_xml) { package.fetch("document") }

      def untitled_paragraphs
        docx_xml.xpath(
          "//w:body/w:p[w:bookmarkStart[starts-with(@w:name, 'untitled-')]]",
        )
      end

      it "keeps the number and body text at all five levels without a title" do
        texts = untitled_paragraphs.map { |p| p.xpath(".//w:t").text }
        expected = (1..5).map { |level| "Body #{level}" }
        expect(texts).to eq(expected)
      end

      # rubocop:disable-next RSpec/ExampleLength
      it "uses template numbering at every untitled depth",
         :aggregate_failures do
        untitled_paragraphs.each_with_index do |paragraph, index|
          expect(numbering_properties(paragraph)).to eq(
            ["a#{index}", numbering_ids.last, (index + 2).to_s],
          )
          suffix = (3..(index + 3)).map { |level| "%#{level}" }.join(".")
          expect(numbering_text(numbering_ids.last, index + 2))
            .to eq("%1%2.#{suffix}\u3000")
        end
      end

      it "numbers the titled chapter without duplicating its literal label" do
        chapter = docx_xml.at_xpath("//w:p[w:bookmarkStart/@w:name='chapter']")
        expect([chapter.xpath(".//w:t").text, *numbering_properties(chapter),
                numbering_text(numbering_ids.first, 1)])
          .to eq(["Titled chapter", "affc", numbering_ids.first, "1",
                  "%1%2\u3000"])
      end

      # rubocop:disable-next RSpec/ExampleLength
      it "keeps body bookmarks and formatting", :aggregate_failures do
        expect(untitled_paragraphs.xpath(".//w:r[w:rPr/w:i]").size).to eq(5)
        names = untitled_paragraphs.xpath("w:bookmarkStart/@w:name")
          .map(&:value)
        expect(names)
          .to include(*(1..5).map { |level| "body-#{level}" })
        expect(untitled_paragraphs.xpath(".//w:tab")).to be_empty
      end

      # rubocop:disable-next RSpec/ExampleLength
      it "does not insert separate title paragraphs" do
        body = docx_xml.xpath(
          "//w:p[w:bookmarkStart/@w:name='chapter']/following-sibling::w:p",
        )
        expected = (1..5).flat_map do |level|
          ["Body #{level}", "Continuation #{level}"]
        end
        expect(body.map { |p| p.xpath(".//w:t").text }.reject(&:empty?))
          .to eq(expected)
      end

      it "leaves continuation paragraphs unnumbered" do
        continuations = docx_xml.xpath(
          "//w:p[w:r/w:t[starts-with(., 'Continuation')]]",
        )
        expect(continuations.xpath("w:pPr/w:numPr")).to be_empty
      end

      it "includes the titled chapter in the TOC but no untitled clauses" do
        targets = docx_xml.xpath("//w:hyperlink/@w:anchor")
          .map(&:value)
        expect(targets).to eq([Metanorma::Iso::Docx::Context.toc_bookmark_name("chapter")])
      end
    end
  end
end
