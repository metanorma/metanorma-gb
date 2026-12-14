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

  # The metanorma-iso fix named in the pending reason, applied to this one
  # renderer instance only. With it in place the pending sample must reach
  # the body, so the pending example turns red once upstream ships the fix.
  let(:upstream_title_fix) do
    Module.new do
      private

      def render_heading(section, doc)
        titles = Array(section.title)
        return super if titles.empty?

        para = heading_paragraph
        with_bookmark(section, para) do
          titles.each { |title| inline_renderer.render_heading(title, para) }
        end
        doc << para
      end

      def heading_paragraph
        para = build_unstyled_paragraph
        style = resolver.heading_style([context.section_depth, 6].min)
        para.style = style if style
        para
      end
    end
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
        "<references-section><title>SAMPLE</title></references-section>",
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

  # Samples whose renderer drops the text upstream; each one runs on its own
  # as a pending example so the rest stay strict and must pass.
  def upstream_drops
    %w[ReferencesSection]
  end

  def render_text_samples(names)
    fragments = text_fragments
    registry.table.filter_map do |klass, renderer|
      name = short_name(klass)
      next unless names.include?(name)

      sample = "Reach#{name}"
      dispatch(klass, fragments.fetch(name).sub("SAMPLE", sample))
      [renderer.class, sample]
    end
  end

  def body_text
    saved_body.xpath(".//w:t | .//m:t", namespaces).text
  end

  def expect_text_samples(names)
    samples = render_text_samples(names)
    expect(samples.size).to eq(names.size)
    text = body_text
    samples.each do |renderer, sample|
      expect(text).to include(sample), "#{renderer} dropped #{sample}"
    end
  end

  it "writes every text renderer's sample into the saved body",
     :aggregate_failures do
    expect_text_samples(text_fragments.keys - upstream_drops)
  end

  it "writes the ReferencesSection sample into the saved body",
     :aggregate_failures do
    pending "metanorma-iso ReferencesRenderer#render_heading passes the " \
            "BasicSection title collection whole and drops its text; fixed " \
            "upstream on metanorma/metanorma-iso card \"ReferencesRenderer" \
            "#render_heading: render each title element in order\""
    expect_text_samples(upstream_drops)
  end

  it "lets the upstream title fix turn the pending sample green" do
    upstream_drops.each do |name|
      registry.lookup(registered_class(name)).singleton_class
        .prepend(upstream_title_fix)
    end
    expect_text_samples(upstream_drops)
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

  # The JIS adapter swallowed errors at zone level (rescue around the
  # preface render), not in dispatch, so drive the public #convert and fail
  # one node in each body zone: no rescue on the way up may return nil.
  describe "rendering errors raised inside a body zone" do
    let(:faulty_adapter) do
      Class.new(described_class) do
        private

        def dispatch(node, doc)
          if node.respond_to?(:id) && node.id == "reach-fault"
            raise IndexError, "reach-fault"
          end

          super
        end
      end.new
    end

    def fault_paragraph
      '<p id="reach-fault">Fault</p>'
    end

    def zone_document(zone)
      fault = ->(name) { zone == name ? fault_paragraph : "" }
      bibitem = '<bibitem id="reach-fault"><formattedref>Fault' \
                "</formattedref></bibitem>"
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <bibdata type="standard"><language>en</language></bibdata>
          <preface><foreword id="foreword"><title>Foreword</title>
            <p>Foreword text.</p>#{fault.call(:preface)}</foreword></preface>
          <sections><clause id="scope"><fmt-title depth="1">1<tab/>Scope</fmt-title>
            <p>Scope text.</p>#{fault.call(:sections)}</clause></sections>
          <annex id="annex"><title>Annex</title>
            <p>Annex text.</p>#{fault.call(:annex)}</annex>
          <bibliography><references id="refs" normative="false"><title>Bibliography</title>
            #{bibitem if zone == :bibliography}</references></bibliography>
        </metanorma>
      XML
    end

    def convert_zone(zone)
      Dir.mktmpdir("registry-reach-fault") do |dir|
        faulty_adapter.convert(zone_document(zone),
                               File.join(dir, "fault.docx"))
      end
    end

    %i[preface sections annex bibliography].each do |zone|
      it "propagates an error raised in the #{zone} zone out of #convert" do
        expect { convert_zone(zone) }.to raise_error(IndexError, "reach-fault")
      end
    end
  end
end
