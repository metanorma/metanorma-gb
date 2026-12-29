# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/isodoc/gb/docx"

RSpec.describe IsoDoc::Gb::Docx::Walker do # rubocop:disable RSpec/SpecFilePathFormat
  let(:xml) do
    File.read(File.expand_path("../../../fixtures/gb/docx/body.xml", __dir__))
  end
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:paragraphs) do
    root = IsoDoc::Gb::Docx::Model::Root.from_xml(xml)
    described_class.new.walk(root, document)
    Nokogiri::XML(document.model.to_xml).xpath("//w:body/w:p")
  end
  let(:expected_paragraphs) do
    [
      %w[affff2 前言], %w[a 说明], ["a", ""], %w[affff2 引言], %w[a 背景],
      %w[a3 范围], %w[a 本文件规定了棉短绒的要求。],
      %w[a0 一级], %w[a4 二级], %w[a8 三级], %w[ab 四级], %w[ac 五级], %w[a 正文],
      %w[affffd 五级无], %w[affff7 四级无], %w[affff3 三级无], %w[af3 二级无],
      %w[affffe 一级无], %w[affffe 无标题], %w[a 下段], %w[a 续段],
      ["a", ""], %w[aff7 试验方法],
      %w[afff8 附录章], %w[afff9 附录一级], %w[affb 附录二级], %w[afff 附录三级],
      %w[afff2 附录四级], %w[afff6 附录五级], %w[a 附录正文], %w[afff7 附录五级无],
      %w[afff3 附录四级无], %w[afff0 附录三级无], %w[affc 附录二级无], %w[afffa 附录一级无]
    ]
  end

  def styled_text
    paragraphs.map do |paragraph|
      [paragraph.at_xpath("w:pPr/w:pStyle/@w:val")&.value,
       paragraph.xpath(".//w:t").text]
    end
  end

  it "styles the preface, chapters, clauses and annexes in document order" do
    expect(styled_text).to eq(expected_paragraphs)
  end

  it "leaves the cover's page break untouched when appending the body" do
    document.page_break
    breaks = paragraphs.xpath("self::w:p[w:r/w:br[@w:type='page']]")
    expect(breaks.map { |p| p.at_xpath("w:pPr/w:pStyle/@w:val")&.value })
      .to eq([nil, "a", "a"])
  end

  it "cancels inherited numbering only on unnumbered headings" do
    plain = paragraphs.xpath("self::w:p[w:pPr/w:numPr/w:numId/@w:val='0']")
    expect(plain.map { |p| p.xpath(".//w:t").text }).to eq(
      %w[五级无 四级无 三级无 二级无 一级无 无标题 附录五级无 附录四级无 附录三级无 附录二级无 附录一级无],
    )
  end

  it "keeps bold and italic runs", :aggregate_failures do
    expect(paragraphs.xpath(".//w:r[w:rPr/w:b]/w:t").text).to eq("棉短绒")
    expect(paragraphs.xpath(".//w:r[w:rPr/w:i]/w:t").text).to eq("要求")
  end

  context "with numbered presentation headings" do
    let(:xml) do
      File.read(File.expand_path("../../../fixtures/gb/docx/numbered_body.xml",
                                 __dir__))
    end
    let(:styles) do
      Zip::File.open(IsoDoc::Gb::Docx::StyleMapping.template_path) do |zip|
        Nokogiri::XML(zip.read("word/styles.xml"))
      end
    end

    # Word inherits level zero from the TCS styles unless the paragraph
    # explicitly selects another level of the body (6) or annex (15) list.
    def heading(id)
      path = "self::w:p[w:bookmarkStart/@w:name='#{id}']"
      para = paragraphs.xpath(path).first
      style = para.at_xpath("w:pPr/w:pStyle/@w:val").value
      props = para.at_xpath("w:pPr/w:numPr") ||
        styles.at_xpath("//w:style[@w:styleId='#{style}']/w:pPr/w:numPr")
      numbering = %w[numId ilvl].map do |key|
        props&.at_xpath("w:#{key}/@w:val")&.value
      end
      [para.xpath(".//w:t").text, style, *numbering]
    end

    it "selects levels for 1, 1.1, 1.1.1, 2 and A.1 without duplicate labels" do
      expect(%w[scope sub nested requirements chapter].map { |id| heading(id) })
        .to eq([%w[范围 a3 6 0], %w[一级 a0 6 1], %w[二级 a4 6 2],
                %w[要求 a3 6 0], %w[附录章 afff8 15 1]])
    end

    it "keeps the introduction's 0.1 outside the chapter list" do
      expect(heading("overview")).to eq(%w[0.1概述 a0 0 0])
    end

    it "cancels the floating title's inherited number before 2.1" do
      expect(heading("floating")).to eq(%w[浮动 a0 0 0])
    end

    it "uses the same annex depth for floating and clause titles" do
      style = heading("chapter")[1]
      expect(heading("discrete")).to eq(["附录浮动", style, "0", "0"])
    end

    it "counts the untitled clause once between 2.1 and 2.3" do
      expect(%w[first inline continued last].map { |id| heading(id) })
        .to eq([%w[一 a0 6 1], %w[无标题条 affffe 6 1],
                ["续段", "a", nil, nil], %w[二 a0 6 1]])
    end
  end

  context "with only the main sections" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <sections>
            <clause id="plain" unnumbered="true"><title>说明</title>
              <p type="floating-title" depth="3">要求</p>
              <p>正文<fn reference="1"><p>脚注</p></fn></p>
            </clause>
            <clause><title>范围</title></clause>
          </sections>
        </metanorma>
      XML
    end

    it "uses the chapter style and cancels only the first chapter's number",
       :aggregate_failures do
      expect(styled_text).to eq([%w[a3 说明], %w[a4 要求], %w[a 正文], %w[a3 范围]])
      number = paragraphs.first.at_xpath("w:pPr/w:numPr/w:numId/@w:val")
      expect(number.value).to eq("0")
      expect(paragraphs.last.xpath("w:pPr/w:numPr")).to be_empty
    end

    it "styles inline footnotes", :aggregate_failures do
      expect(paragraphs.xpath(".//w:footnoteReference").size).to eq(1)
      footnote = document.model.footnotes.footnote_entries.last
      expect(footnote.paragraphs.first.style.value).to eq("FootnoteText")
    end
  end
end
