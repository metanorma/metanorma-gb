# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/isodoc/gb/docx"
require "tmpdir"

RSpec.describe IsoDoc::Gb::Docx::Adapter do # rubocop:disable RSpec/SpecFilePathFormat
  let(:document) do
    Dir.mktmpdir("gb-terms") do |dir|
      path = File.join(dir, "standard.docx")
      described_class
        .new(template_path: IsoDoc::Gb::Docx::StyleMapping.template_path)
        .convert(source, path)
      Uniword.load(path)
    end
  end
  let(:body) { Nokogiri::XML(document.to_xml).at_xpath("//w:body") }

  def presentation(sections)
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <sections>
          <clause id="s" displayorder="1"><title>范围</title><p>甲</p></clause>
          #{sections}
          <clause id="r" displayorder="3"><title>要求</title><p>乙</p></clause>
        </sections>
      </metanorma>
    XML
  end

  # The paragraphs after the contents, including those in table cells.
  def content
    body.xpath(".//w:p[not(w:pPr/w:pStyle/@w:val='afffe')]")
      .reject { |para| para.xpath(".//w:br[@w:type='page']").any? }.drop(1)
  end

  def texts
    content.map { |para| para.xpath(".//w:t").text }.reject(&:empty?)
  end

  def paragraph(text)
    content.find { |para| para.xpath(".//w:t").text == text }
  end

  def value(para, path)
    para.at_xpath("w:pPr/#{path}/@w:val")&.value
  end

  def dead_links
    names = body.xpath(".//w:bookmarkStart/@w:name").map(&:value)
    body.xpath(".//w:hyperlink/@w:anchor").map(&:value) - names
  end

  context "with an unnumbered term" do
    let(:source) do
      presentation(<<~XML)
        <terms id="t" displayorder="2"><title>术语和定义</title>
          <term id="t1">
            <preferred><expression><name>测量值</name></expression></preferred>
            <definition><verbal-definition><p>仪器给出的数值。</p></verbal-definition></definition>
          </term>
        </terms>
      XML
    end

    it "keeps the terms between their neighbours", :aggregate_failures do
      expect(texts)
        .to eq(%w[范围 甲 术语和定义 测量值 仪器给出的数值。 要求 乙])
      expect(value(paragraph("术语和定义"), "w:pStyle")).to eq("a3")
      expect(dead_links).to be_empty
    end
  end

  context "with presentation terms" do
    let(:source) do
      presentation(<<~XML)
        <terms id="t" displayorder="2">
          <fmt-title><span class="fmt-caption-label"><semx element="autonum">2</semx></span><span class="fmt-caption-delim"><tab/></span><semx element="title">术语和定义</semx></fmt-title>
          <term id="t1">
            <fmt-name><span class="fmt-caption-label"><semx element="autonum">2</semx><span class="fmt-autonum-delim">.</span><semx element="autonum">1</semx></span></fmt-name>
            <fmt-preferred><p><semx element="preferred"><strong>测量值</strong></semx></p><p><semx element="preferred"><strong/></semx></p></fmt-preferred>
            <fmt-admitted><p><semx element="admitted">量值</semx></p></fmt-admitted>
            <fmt-deprecates><p>被取代： <semx element="deprecates">读数</semx></p><p>被取代： <semx element="deprecates"/></p></fmt-deprecates>
            <fmt-definition><semx element="definition"><p>仪器给出的数值。</p></semx></fmt-definition>
            <termexample><fmt-name><span class="fmt-caption-label">示例：</span></fmt-name><p>例子。</p></termexample>
            <termnote autonum="1"><fmt-name><span class="fmt-caption-label">注<semx element="autonum">1</semx></span><span class="fmt-label-delim">：</span></fmt-name><p>说明一。</p></termnote>
            <fmt-termsource>［来源：测量指南］</fmt-termsource>
          </term>
        </terms>
      XML
    end

    it "renders every part once, without the blank designations" do
      expect(texts).to eq(
        ["范围", "甲", "术语和定义", "测量值", "量值", "被取代： 读数",
         "仪器给出的数值。", "示例：", "例子。", "注1：说明一。",
         "［来源：测量指南］", "要求", "乙"],
      )
    end

    it "lets Word number the term one level below its section" do
      number = content.find do |para|
        para.at_xpath("w:bookmarkStart[@w:name='t1']")
      end
      paths = %w[w:pStyle w:numPr/w:numId w:numPr/w:ilvl]
      expect(paths.map { |path| value(number, path) }).to eq(%w[affffe 6 1])
    end

    it "does not number labelled notes and examples again" do
      labels = %w[示例： 注1：说明一。].map { |text| paragraph(text) }
      expect(labels.map { |para| value(para, "w:numPr/w:numId") })
        .to eq(%w[0 0])
    end
  end

  context "with a symbols section" do
    let(:source) do
      presentation(<<~XML)
        <definitions id="d" displayorder="2"><title>符号</title>
          <p>符号说明</p>
          <dl id="dl"><dt>a</dt><dd><p>长度</p></dd><dt>b</dt><dd><p>宽度</p><ul><li><p>毫米</p></li></ul></dd></dl>
        </definitions>
      XML
    end

    it "keeps the symbols and their text", :aggregate_failures do
      expect(texts)
        .to eq(%w[范围 甲 符号 符号说明 a 长度 b 宽度 毫米 要求 乙])
      expect(value(paragraph("符号"), "w:pStyle")).to eq("a3")
      expect(dead_links).to be_empty
    end
  end

  context "with a compiled document" do
    let(:source) do
      adoc = File.read(File.expand_path("../../../fixtures/set2025_blocks.adoc",
                                        __dir__))
      xml = Asciidoctor.convert(adoc, backend: :gb, header_footer: true)
      IsoDoc::Gb::PresentationXMLConvert.new({}).convert("test", xml, true)
    end

    it "renders the terms and resolves every contents link",
       :aggregate_failures do
      expect(texts).to include("术语和定义", "仪器给出的数值。",
                               "相同条件下测量结果的一致程度。")
      expect(dead_links).to be_empty
    end
  end
end
