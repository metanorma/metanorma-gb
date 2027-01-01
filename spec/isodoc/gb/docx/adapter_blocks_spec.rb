# frozen_string_literal: true

require_relative "../../../spec_helper"
require "isodoc/gb/docx"
require "tmpdir"
require "zip"

# The GB table, figure and note/example renderers, reached through #convert.
RSpec.describe IsoDoc::Gb::Docx::Adapter do # rubocop:disable RSpec/SpecFilePathFormat
  let(:image) do
    "data:image/png;base64," \
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMC" \
      "AO+aL1sAAAAASUVORK5CYII="
  end
  let(:thead) { "" }
  let(:source) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <bibdata type="standard"><language>zh</language></bibdata>
        #{preface}
        <sections>
          <clause id="c1"><fmt-title depth="1">1<tab/>范围</fmt-title>
            <table id="t1">#{label('表', 1)}#{thead}<tbody><tr><td>单元格</td></tr></tbody></table>
            <figure id="f1">#{label('图', 1)}<fmt-name>Figure 1</fmt-name>
              <image src="#{image}"/></figure>
            <note id="n1">#{label('注')}<p id="n1p">单独的注。</p></note>
            <example id="e1">#{label('示例')}<p id="e1p">单独的示例。</p></example>
          </clause>
          <clause id="c2"><fmt-title depth="1">2<tab/>要求</fmt-title>
            <note id="n2">#{label('注', 1)}<p>第一个注。</p></note>
            <note id="n3">#{label('注', 2)}<p>第二个注。</p></note>
            <example id="e2">#{label('示例', 1)}<p>第一个示例。</p></example>
            <example id="e3">#{label('示例', 2)}<p>第二个示例。</p></example>
          </clause>
        </sections>
      </metanorma>
    XML
  end
  let(:package) do
    Dir.mktmpdir("gb-blocks") do |dir|
      path = File.join(dir, "blocks.docx")
      convert_document(path)
      Zip::File.open(path) do |zip|
        %w[document styles].to_h do |part|
          [part, Nokogiri::XML(zip.read("word/#{part}.xml"))]
        end
      end
    end
  end
  let(:constructs) do
    YAML.safe_load_file(
      File.expand_path("../../../../data/gb/style_mapping.yml", __dir__),
    ).fetch("constructs")
  end

  def convert_document(path)
    described_class.new.convert(source, path)
  end

  def preface
    ""
  end

  def label(name, number = nil)
    autonum = %( <semx element="autonum">#{number}</semx>) if number
    "<fmt-name><span class=\"fmt-caption-label\">" \
      "<span class=\"fmt-element-name\">#{name}</span>#{autonum}" \
      "</span></fmt-name>"
  end

  # The one style the canonical map names for a construct key, as the
  # style id the saved package carries.
  def style_for(key)
    names = constructs.select { |_, keys| Array(keys).include?(key) }.keys
    expect(names.size).to eq(1), "#{key} maps to #{names.inspect}"
    style_id(names.first)
  end

  def style_id(name)
    package.fetch("styles")
      .at_xpath("//w:style[w:name/@w:val='#{name}']/@w:styleId").value
  end

  def body
    package.fetch("document")
  end

  def bookmarked(id)
    body.at_xpath("//w:body/w:p[w:bookmarkStart/@w:name='#{id}']")
  end

  def p_style(paragraph)
    paragraph.at_xpath("w:pPr/w:pStyle/@w:val")&.value
  end

  it "styles the table caption and cell paragraphs", :aggregate_failures do
    expect(p_style(bookmarked("t1"))).to eq(style_for("table/name"))
    cell = body.at_xpath("//w:tbl//w:p[.//w:t = '单元格']")
    expect(p_style(cell)).to eq(style_for("table//p"))
  end

  context "with a table header row" do
    let(:thead) { "<thead><tr><th>表头</th></tr></thead>" }

    it "repeats it through the GB table renderer" do
      expect(body.xpath("//w:tbl/w:tr[w:trPr/w:tblHeader]//w:t").map(&:text))
        .to eq(["表头"])
    end
  end

  it "styles the Chinese and English figure captions", :aggregate_failures do
    caption = bookmarked("f1")
    english = caption.at_xpath("following-sibling::w:p[1]")
    expect(p_style(caption)).to eq(style_for("figure/name"))
    expect([p_style(english), english.xpath(".//w:t").text])
      .to eq([style_for("figure/name[@language=en]"), "Figure 1"])
  end

  context "with markup in the second-language caption" do
    let(:source) do
      caption = label("Figure", 1)
        .sub("</fmt-name>", ' <semx element="name">Picture</semx></fmt-name>')
      super().sub("<fmt-name>Figure 1</fmt-name>", caption)
    end

    it "keeps the label and the title of the caption" do
      english = bookmarked("f1").at_xpath("following-sibling::w:p[1]")
      expect(english.xpath(".//w:t").text).to eq("Figure 1 Picture")
    end
  end

  it "does not renumber or bookmark the translation", :aggregate_failures do
    english = bookmarked("f1").at_xpath("following-sibling::w:p[1]")
    expect(english.at_xpath("w:pPr/w:numPr/w:numId/@w:val").value).to eq("0")
    expect(english.xpath("w:bookmarkStart")).to be_empty
  end

  context "when formatted caption models discard the language" do
    let(:source) do
      super().sub(label("表", 1), '<fmt-name language="en">Table 1</fmt-name>')
    end

    before do
      model = Metanorma::Document::Components::Inline::FmtNameElement
      allow(model).to receive(:from_xml).and_wrap_original do |parse, *args|
        name = parse.call(*args)
        if name.respond_to?(:language)
          name.singleton_class.undef_method(:language)
        end
        name
      end
    end

    it "uses the XML language for a single English caption" do
      expect(p_style(bookmarked("t1")))
        .to eq(style_for("table/name[@language=en]"))
    end
  end

  context "when convert_model reuses block IDs from an earlier conversion" do
    def convert_document(path)
      adapter = described_class.new
      caption = '<fmt-name language="en">Old table</fmt-name>'
      first = source.sub(label("表", 1), caption)
      adapter.convert(first, File.join(File.dirname(path), "first.docx"))
      adapter.convert_model(second_model, path)
    end

    def second_model
      xml = source.sub(label("表", 1), "<fmt-name>New table</fmt-name>")
        .sub("#{label('图', 1)}<fmt-name>Figure 1</fmt-name>",
             "<fmt-name>New figure</fmt-name>")
      Metanorma::Gb::Document::Root.from_xml(xml)
    end

    it "renders only the second model's captions", :aggregate_failures do
      expect(bookmarked("t1").xpath(".//w:t").text).to eq("New table")
      expect(bookmarked("f1").xpath(".//w:t").text).to eq("New figure")
      expect(body.xpath("//w:t").map(&:text)).not_to include("Figure 1")
    end
  end

  context "with links in monospace caption text" do
    let(:source) do
      caption = %(<fmt-name language="en">#{link('Data')}</fmt-name>)
      super().sub(label("表", 1), caption)
        .sub("Figure 1", link("Diagram"))
    end

    def link(text)
      %(<semx element="name"><tt><link target="https://example.org/">#{text}</link></tt></semx>)
    end

    def linked_text(paragraph)
      paragraph.xpath(".//w:hyperlink[@r:id]//w:t").text
    end

    # Older TtElement models only bind links inside a semx wrapper.
    it "binds both captions after monospace preprocessing" do
      adapter = described_class.new
      adapter.send(:parse_xml, source)
      expect(wrapped_links(adapter)).to eq(%w[Data Diagram])
    end

    def wrapped_links(adapter)
      table = adapter.instance_variable_get(:@table_captions).fetch("t1")
      figure = adapter.instance_variable_get(:@figure_captions).fetch("f1")
      [table.fmt_name.first, figure.fmt_name.last].map do |name|
        xml = Nokogiri::XML(name.to_xml).remove_namespaces!
        xml.xpath("//tt/semx[@element='tt']/link").text
      end
    end

    it "keeps links in tagged and repeated captions", :aggregate_failures do
      english = bookmarked("f1").at_xpath("following-sibling::w:p[1]")
      expect(linked_text(bookmarked("t1"))).to eq("Data")
      expect(linked_text(english)).to eq("Diagram")
    end
  end

  it "styles a lone note and example as unnumbered", :aggregate_failures do
    expect(p_style(bookmarked("n1"))).to eq(style_for("note"))
    expect(p_style(bookmarked("e1"))).to eq(style_for("example"))
  end

  context "with bilingual notes" do
    let(:source) do
      super().sub(%r{<note id="n1">.*?</note>}, <<~XML)
        <note id="n1">#{bilingual_labels}
          <p language="zh">单独的注。</p>
          <p language="en">Single.</p>
        </note>
      XML
        .sub(%r{<note id="n2">.*?</note>}, english_first_note)
        .sub(%r{<note id="n3">.*?</note>}, numbered_note)
    end

    def english_first_note
      <<~XML
        <note id="n2">#{bilingual_labels(1)}
          <p language="en">First.</p>
          <p language="zh">第一个注。</p>
          <p>补充。</p>
        </note>
      XML
    end

    def numbered_note
      <<~XML
        <note id="n3">#{bilingual_labels(2)}
          <p>第二个注。</p>
          <p language="zh">后续。</p>
          <p language="en">Second.</p>
        </note>
      XML
    end

    def bilingual_labels(number = nil)
      label("注", number).sub("<fmt-name>", '<fmt-name language="zh">') +
        label("NOTE", number).sub("<fmt-name>", '<fmt-name language="en">')
    end

    def styled_paragraphs(id, count)
      first = bookmarked(id)
      rest = first.xpath("following-sibling::w:p").first(count - 1)
      [first, *rest].map do |para|
        [p_style(para), para.xpath(".//w:t").text]
      end
    end

    context "with two paragraphs in each language" do
      let(:source) do
        super().sub('<p language="en">Second.</p>',
                    '<p language="en">A.</p><p language="en">B.</p>')
          .sub('<p language="en">First.</p>',
               '<p language="en">First.</p><p language="en">More.</p>')
      end

      it "labels only the first English paragraph and continues the second" do
        english = style_for("note[numbered][@language=en]")
        expected = [[english, "NOTE 2: A."], [style_id("注×:后续"), "B."]]
        expect(styled_paragraphs("n3", 4).last(2)).to eq(expected)
      end

      it "defers the Chinese lead past the English continuation" do
        expected = [[style_id("注×:后续"), "More."],
                    [style_for("note[numbered]"), "第一个注。"]]
        expect(styled_paragraphs("n2", 3).drop(1)).to eq(expected)
      end
    end

    context "with English as the document language" do
      let(:source) do
        super().sub("<language>zh</language>", "<language>en</language>")
          .sub(bilingual_labels(2), english_labels)
          .sub(label("表", 1), english_first_captions)
          .sub("#{label('图', 1)}<fmt-name>Figure 1</fmt-name>", figure_names)
          .sub("</sections>", "</sections>#{annex_figure}")
      end

      def figure_names
        <<~XML
          <fmt-name language="en">Figure 1　Picture</fmt-name>
          <fmt-name language="zh">图1　图样</fmt-name>
        XML
      end

      def annex_figure
        <<~XML
          <annex id="a1"><fmt-title>Annex A</fmt-title>
            <figure id="f2">#{figure_names}<image src="#{image}"/></figure>
          </annex>
        XML
      end

      it "styles the English-first body figure by caption language" do
        english = style_for("figure/name[@language=en]")
        chinese = style_for("figure/name")
        expected = [[english, "Figure 1　Picture"], [chinese, "图1　图样"]]
        expect(styled_paragraphs("f1", 2)).to eq(expected)
      end

      it "uses the annex style for the Chinese translation of a figure" do
        english = style_for("figure/name[@language=en]")
        chinese = style_for("annex/figure/name")
        expect(styled_paragraphs("f2", 2)).to eq([[english, "Figure 1　Picture"],
                                                  [chinese, "图1　图样"]])
      end

      def english_labels
        label("NOTE", 2).sub("<fmt-name>", '<fmt-name language="en">') +
          label("注", 2).sub("<fmt-name>", '<fmt-name language="zh">')
      end

      def english_first_captions
        <<~XML
          <fmt-name language="en">Table 1 — Data</fmt-name>
          <fmt-name language="zh">表1　数据</fmt-name>
        XML
      end

      it "prints the English label only on the English note paragraph" do
        english = style_for("note[numbered][@language=en]")
        expected = [[style_for("note[numbered]"), "第二个注。"],
                    [style_id("注×:后续"), "后续。"], [english, "NOTE 2: Second."]]
        expect(styled_paragraphs("n3", 3)).to eq(expected)
      end

      it "styles table captions by language in presentation order" do
        english = style_for("table/name[@language=en]")
        expected = [[english, "Table 1 — Data"],
                    [style_for("table/name"), "表1　数据"]]
        expect(styled_paragraphs("t1", 2)).to eq(expected)
      end
    end

    context "when a list precedes the paragraphs" do
      let(:source) do
        list = "<ul><li><p>项目</p></li></ul>"
        super().sub("<p>第二个注。</p>", "#{list}<p language='zh'>第二个注。</p>")
      end

      def list_note
        lead = bookmarked("n3")
        chinese = lead.at_xpath("following-sibling::w:p[.//w:t='第二个注。'][1]")
        [lead, chinese]
      end

      it "numbers only the empty lead and continues the Chinese text" do
        expected = [[style_for("note[numbered]"), /\A[1-9]\d*\z/],
                    [style_id("注×:后续"), "0"]]
        expect(list_note.map do |para|
          [p_style(para), para.at_xpath("w:pPr/w:numPr/w:numId/@w:val").value]
        end).to match(expected)
      end
    end

    context "with an English-only body between bilingual notes" do
      let(:source) do
        super().sub(numbered_note, numbered_note + more_notes)
      end

      def more_notes
        <<~XML
          <note id="n4">#{bilingual_labels(3)}
            <p language="en">Only English paragraph.</p>
          </note>
          <note id="n5">#{bilingual_labels(4)}
            <p language="zh">带列表。</p>
            <p language="en">With list.</p>
          </note>
        XML
      end

      def sequence_ids
        first = bookmarked("n2").at_xpath("following-sibling::w:p[1]")
        leads = [first, *%w[n3 n4 n5].map { |id| bookmarked(id) }]
        leads.map { |p| p.at_xpath("w:pPr/w:numPr/w:numId/@w:val")&.value }
      end

      it "advances the clause sequence once for each of the four notes",
         :aggregate_failures do
        expect(sequence_ids.uniq).to match([/\A[1-9]\d*\z/])
        expect(styled_paragraphs("n5", 2).last.last).to eq("NOTE 4: With list.")
      end
    end

    it "labels the English paragraph of a lone Chinese note" do
      english = style_for("note[@language=en]")
      expect(styled_paragraphs("n1", 2)).to eq([[style_for("note"), "单独的注。"],
                                                [english, "NOTE: Single."]])
    end

    it "repeats the Chinese note number on the English paragraph" do
      english = style_for("note[numbered][@language=en]")
      expected = [[style_for("note[numbered]"), "第二个注。"],
                  [style_id("注×:后续"), "后续。"], [english, "NOTE 2: Second."]]
      expect(styled_paragraphs("n3", 3)).to eq(expected)
    end

    it "starts Chinese numbering after the English translation" do
      english = style_for("note[numbered][@language=en]")
      expected = [[english, "NOTE 1: First."],
                  [style_for("note[numbered]"), "第一个注。"],
                  [style_id("注×:后续"), "补充。"]]
      expect(styled_paragraphs("n2", 3)).to eq(expected)
    end

    it "keeps both Chinese leads in the same automatic numbering sequence" do
      first = bookmarked("n2").at_xpath("following-sibling::w:p[1]")
      number = "w:pPr/w:numPr/w:numId/@w:val"
      ids = [first, bookmarked("n3")].map { |p| p.at_xpath(number)&.value }
      expect(ids.uniq).to match([/\A[1-9]\d*\z/])
    end
  end

  it "styles numbered notes and examples" do
    expect(%w[n2 n3 e2 e3].map { |id| p_style(bookmarked(id)) })
      .to eq([*[style_for("note[numbered]")] * 2,
              *[style_for("example[numbered]")] * 2])
  end

  it "leaves the label to Word numbering instead of the body text" do
    expect(%w[n1 n2 e1 e2].map { |id| bookmarked(id).xpath(".//w:t").text })
      .to eq(%w[单独的注。 第一个注。 单独的示例。 第一个示例。])
  end

  it "numbers the notes of one clause in one sequence" do
    num_ids = %w[n2 n3].map do |id|
      bookmarked(id).at_xpath("w:pPr/w:numPr/w:numId/@w:val").value
    end
    expect(num_ids.uniq.size).to eq(1)
  end

  context "with numbered notes in the foreword and the introduction" do
    def preface
      <<~XML
        <preface>
          <foreword id="fw"><fmt-title depth="1">前言</fmt-title>
            <note id="fwn1">#{label('注', 1)}<p>前言注一。</p></note>
            <note id="fwn2">#{label('注', 2)}<p>前言注二。</p></note>
          </foreword>
          <introduction id="in"><fmt-title depth="1">引言</fmt-title>
            <note id="inn1">#{label('注', 1)}<p>引言注一。</p></note>
            <note id="inn2">#{label('注', 2)}<p>引言注二。</p></note>
          </introduction>
        </preface>
      XML
    end

    def num_id(id)
      bookmarked(id).at_xpath("w:pPr/w:numPr/w:numId/@w:val").value
    end

    it "restarts the introduction's notes rather than continuing the " \
       "foreword's", :aggregate_failures do
      expect(num_id("fwn2")).to eq(num_id("fwn1"))
      expect(num_id("inn2")).to eq(num_id("inn1"))
      expect(num_id("inn1")).not_to eq(num_id("fwn1"))
      expect([num_id("fwn1"), num_id("inn1")]).not_to include(num_id("n2"))
    end
  end
end
