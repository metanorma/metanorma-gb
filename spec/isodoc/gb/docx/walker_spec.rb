# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/isodoc/gb/docx"

RSpec.describe IsoDoc::Gb::Docx::Walker do # rubocop:disable RSpec/SpecFilePathFormat
  let(:xml) do
    File.read(File.expand_path("../../../fixtures/gb/docx/body.xml", __dir__))
  end
  let(:root) { IsoDoc::Gb::Docx::Model::Root.from_xml(xml) }
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:paragraphs) do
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
