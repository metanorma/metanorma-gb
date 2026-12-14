# frozen_string_literal: true

require_relative "../../spec_helper"
require "isodoc/gb/docx"
require "tmpdir"
require "zip"

RSpec.describe IsoDoc::Gb::Docx::Adapter do # rubocop:disable RSpec/SpecFilePathFormat
  let(:adapter) { described_class.new }
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:registry) do
    adapter.send(:reset_state, document)
    adapter.instance_variable_get(:@registry)
  end

  def text_fragments
    {
      "AdmonitionBlock" =>
        "<admonition type='warning'><p>SAMPLE</p></admonition>",
      "QuoteBlock" => "<quote><p>SAMPLE</p></quote>",
      "ExampleBlock" => "<example><p>SAMPLE</p></example>",
      "NoteBlock" => "<note><p>SAMPLE</p></note>",
      "ParagraphBlock" => "<p>SAMPLE</p>",
      "OrderedList" => "<ol><li><p>SAMPLE</p></li></ol>",
      "UnorderedList" => "<ul><li><p>SAMPLE</p></li></ul>",
      "TableBlock" => "<table><tbody><tr><td>SAMPLE</td></tr></tbody></table>",
      "DefinitionList" => "<dl><dt>SAMPLE</dt><dd><p>Definition</p></dd></dl>",
      "FigureBlock" => "<figure><fmt-name>SAMPLE</fmt-name></figure>",
      "SourcecodeBlock" => "<sourcecode>SAMPLE</sourcecode>",
      "FormulaBlock" =>
        "<formula><fmt-stem><semx>" \
        "<math xmlns='http://www.w3.org/1998/Math/MathML'>" \
        "<mi>SAMPLE</mi></math>" \
        "</semx></fmt-stem></formula>",
      "IsoAnnexSection" => "<annex><fmt-title>SAMPLE</fmt-title></annex>",
      "IsoTermsSection" => "<terms><fmt-title>SAMPLE</fmt-title></terms>",
      "IsoClauseSection" => "<clause><fmt-title>SAMPLE</fmt-title></clause>",
      "DefinitionSection" =>
        "<definitions><fmt-title>SAMPLE</fmt-title></definitions>",
      "StandardReferencesSection" =>
        "<references><fmt-title>SAMPLE</fmt-title></references>",
      "ReferencesSection" =>
        "<references-section><title>" \
        "<content><content>SAMPLE</content></content>" \
        "</title></references-section>",
      "IsoTerm" => "<term><fmt-name>SAMPLE</fmt-name></term>",
      "BibliographicItem" =>
        "<bibitem><formattedref>SAMPLE</formattedref></bibitem>",
      "AmendBlock" => "<amend><description><p>SAMPLE</p></description></amend>",
    }
  end

  def image_source
    "data:image/png;base64," \
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMC" \
      "AO+aL1sAAAAASUVORK5CYII="
  end

  def structures
    {
      "PageBreakElement" => ["<pagebreak/>", "w:p/w:r/w:br[@w:type='page']"],
      "HorizontalRuleElement" => ["<hr/>",
                                  "w:p/w:pPr/w:pBdr/w:bottom[@w:val='single']"],
      "Image" => ["<image src='#{image_source}'/>",
                  "w:p/w:r/w:drawing//a:blip[@r:embed != '']"],
    }
  end

  def bookmark
    '<bookmark id="reach_anchor"/>'
  end

  def namespaces
    Set2025::DocxPackage::NAMESPACES.merge(
      "a" => "http://schemas.openxmlformats.org/drawingml/2006/main",
      "m" => "http://schemas.openxmlformats.org/officeDocument/2006/math",
      "r" => "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
    )
  end

  def model(klass, fragment)
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) { klass.from_xml(fragment) }
  end

  def dispatch(klass, fragment)
    adapter.send(:dispatch, model(klass, fragment), document)
  end

  def saved_body
    Dir.mktmpdir("registry-reach") do |dir|
      path = File.join(dir, "registry.docx")
      adapter.send(:save_document, document.model, path)
      Zip::File.open(path) do |zip|
        Nokogiri::XML(zip.read("word/document.xml"))
          .at_xpath("/w:document/w:body", namespaces)
      end
    end
  end

  def short_name(klass)
    klass.name.split("::").last
  end

  def registered_class(name)
    registry.table.keys.find { |klass| short_name(klass) == name } ||
      raise("No registry entry for #{name}")
  end

  it "classifies every registry entry exactly once" do
    expect(registry.table.keys.map { |klass| short_name(klass) })
      .to contain_exactly(*text_fragments.keys, *structures.keys, "Bookmark")
  end

  def render_text_samples
    fragments = text_fragments
    registry.table.filter_map do |klass, renderer|
      name = short_name(klass)
      next unless fragments.key?(name)

      sample = "Reach#{name}"
      dispatch(klass, fragments.fetch(name).sub("SAMPLE", sample))
      [renderer.class, sample]
    end
  end

  def body_text
    saved_body.xpath(".//w:t | .//m:t", namespaces).text
  end

  it "writes every text renderer's sample into the saved body",
     :aggregate_failures do
    samples = render_text_samples
    text = body_text
    samples.each do |renderer, sample|
      expect(text).to include(sample), "#{renderer} dropped #{sample}"
    end
  end

  def render_structures
    fixtures = structures
    registry.table.keys.filter_map do |klass|
      next unless fixtures.key?(short_name(klass))

      fragment, xpath = fixtures.fetch(short_name(klass))
      dispatch(klass, fragment)
      [klass, xpath]
    end
  end

  it "writes each structural element into the saved body",
     :aggregate_failures do
    checks = render_structures
    body = saved_body
    checks.each do |klass, xpath|
      expect(body.xpath(xpath, namespaces).size).to eq(1), "#{klass}: #{xpath}"
    end
  end

  # null_renderer.rb:7-9: InlineRenderers::BookmarkRenderer emits the anchor.
  it "returns nil and leaves the document untouched for a standalone bookmark",
     :aggregate_failures do
    klass = registered_class("Bookmark")
    expect(registry.lookup(klass)).to be_a(IsoDoc::Iso::Docx::Renderers::NullRenderer)
    before = document.model.to_xml
    expect(dispatch(klass, bookmark)).to be_nil
    expect(document.model.to_xml).to eq(before)
  end

  it "writes the same bookmark anchor inline in a paragraph" do
    dispatch(registered_class("ParagraphBlock"),
             "<p>Before#{bookmark}after</p>")
    range = "w:p/w:bookmarkStart[@w:name='reach_anchor' and @w:id " \
            "and @w:id = following-sibling::w:bookmarkEnd/@w:id]"
    expect(saved_body.xpath(range, namespaces).size).to eq(1)
  end

  it "propagates a rendering error to the caller" do
    klass = registered_class("ParagraphBlock")
    document.model.body.paragraphs.freeze
    expect do
      dispatch(klass, "<p>Cannot append</p>")
    end.to raise_error(FrozenError)
  end
end
