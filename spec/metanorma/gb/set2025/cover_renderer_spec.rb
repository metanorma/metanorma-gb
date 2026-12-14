# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Gb::Set2025::CoverRenderer do
  let(:scope) { "national" }
  let(:prefix) { "GB" }
  let(:mandate) { "recommended" }
  let(:identifier) { "GB/T 20223" }

  let(:router) do
    Metanorma::Gb::Set2025::Router.new(
      gbscope: scope, gbmandate: mandate, gbprefix: prefix,
    )
  end

  def word_ns
    "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
  end

  def replaces
    <<~XML
      <relation type="obsoletes">
        <bibitem><docidentifier>GB/T 20223-2006</docidentifier></bibitem>
      </relation>
    XML
  end

  def draft_paragraphs
    paragraphs(
      stage: 30, relation: replaces,
      created: '<date type="created"><on>2026-12-05</on></date>',
      classification: "<security-classification>内部</security-classification>"
    )
  end

  def expected_draft
    [
      ["afff9", "ICS  "],
      ["afff9", "59.060.10"],
      ["afff9", "CCS  "],
      ["afff9", "W11"],
      ["affff6", "中华人民共和国国家标准"],
      ["affffffffff3", "GB/T 20223"],
      ["affffffffff4", "代替 GB/T 20223-2006"],
      ["afff5", ""],
      ["affff6", ""],
      ["affffffffff5", "棉短绒"],
      ["afff5", ""],
      ["afffffff5", "Cotton & linter"],
      ["afff5", ""],
      ["afffffff5", "（ISO 10390-1:2016，IDT）"],
      ["afffffff5", "（征求意见稿）"],
      ["afffffff5", "（本稿完成日期：2026-12-05）"],
      ["afffffff5", "在提交反馈意见时，请将您知道的相关专利连同支持性文件一并附上。"],
      ["affffffffff1", "2026-12-20发布"],
      ["affffffffff2", "2027-07-01实施"],
      ["afff5", ""],
    ]
  end

  def expected_published
    [
      ["afff9", "ICS  "],
      ["afff9", "59.060.10"],
      ["afff9", "CCS  "],
      ["afff9", "W11"],
      ["affff6", "中华人民共和国国家标准"],
      ["affffffffff3", "GB/T 20223"],
      ["afff5", ""],
      ["affff6", ""],
      ["affffffffff5", "棉短绒"],
      ["afff5", ""],
      ["afffffff5", "Cotton & linter"],
      ["afff5", ""],
      ["afffffff5", "（ISO 10390-1:2016，IDT）"],
      ["affffffffff1", "2026-12-20发布"],
      ["affffffffff2", "2027-07-01实施"],
      ["afff5", ""],
    ]
  end

  def bibdata(stage:, relation: "", classification: "", created: "")
    Metanorma::Gb::Document::Root.from_xml(<<~XML).bibdata
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <bibdata type="standard">
          <language>zh</language>
          <title language="zh" type="title-main">棉短绒</title>
          <title language="en" type="title-main">Cotton &amp; linter</title>
          <docidentifier type="gb">#{identifier}</docidentifier>
          <status><stage>#{stage}</stage></status>
          #{created}
          <date type="published"><on>2026-12-20</on></date>
          <date type="implemented"><on>2027-07-01</on></date>
          <relation type="adoptedFrom">
            <description>identical</description>
            <bibitem><docidentifier>ISO 10390-1:2016</docidentifier></bibitem>
          </relation>
          #{relation}
          <ext>
            <gbtype><gbscope>#{scope}</gbscope><gbprefix>#{prefix}</gbprefix><gbmandate>#{mandate}</gbmandate></gbtype>
            <ics><code>59.060.10</code></ics>
            <ccs>W11</ccs>
            #{classification}
          </ext>
        </bibdata>
        <sections/>
      </metanorma>
    XML
  end

  def paragraphs(**fields)
    renderer = described_class.new(bibdata(**fields), router: router)
    builder = Nokogiri::XML::Builder.new do |xml|
      xml["w"].body("xmlns:w" => word_ns) { renderer.render(xml) }
    end
    paragraph_values(builder.doc)
  end

  def paragraph_values(doc)
    doc.xpath("/w:body/w:p", "w" => word_ns).map do |paragraph|
      [paragraph.at_xpath("w:pPr/w:pStyle/@w:val").value,
       paragraph.xpath("w:r/w:t").text]
    end
  end

  it "renders national GB/T draft fields in the layout's order and styles" do
    expect(draft_paragraphs).to eq(expected_draft)
  end

  it "omits absent supersedes and security lines and published draft fields" do
    expect(paragraphs(stage: 60)).to eq(expected_published)
  end

  context "with a national guidance document" do
    let(:mandate) { "guidelines" }
    let(:identifier) { "GB/Z 1-2026" }

    it "prints the GB/Z designation" do
      expect(paragraphs(stage: 60)[4])
        .to eq(["affff6", "中华人民共和国国家标准化指导性技术文件"])
    end
  end

  context "with a local standard" do
    let(:scope) { "local" }
    let(:prefix) { "11" }
    let(:identifier) { "DB11/T 1-2026" }

    it "includes the region in the kind line and preserves its blank spacer" do
      kinds = paragraphs(stage: 60).select { |row| row.first == "affff6" }
      expect(kinds).to eq([["affff6", "北京市地方标准"], ["affff6", ""]])
    end
  end

  context "with a sector standard" do
    let(:scope) { "sector" }
    let(:prefix) { "AQ" }
    let(:identifier) { "AQ/T 1-2026" }

    it "includes the sector in the kind line without template padding" do
      kinds = paragraphs(stage: 60).select { |row| row.first == "affff6" }
      expect(kinds).to eq([["affff6", "中华人民共和国安全生产行业标准"], ["affff6", ""]])
    end
  end

  context "with a professional standard" do
    let(:scope) { "professional" }
    let(:prefix) { "AQ" }
    let(:identifier) { "AQ/T 1-2026" }

    it "prints the Chinese sector kind and issuer", :aggregate_failures do
      result = paragraphs(stage: 60)
      expect(result).to include(["affff6", "中华人民共和国安全生产行业标准"])
      expect(result).to include(["affffffff5", "国家安全生产管理局　　发布"])
    end
  end

  context "with a group standard" do
    let(:mandate) { "mandatory" }
    let(:scope) { "social-group" }
    let(:prefix) { "ABC" }
    let(:identifier) { "T/ABC 1-2026" }

    it "puts the group designation between the CCS value and the identifier" do
      expect(paragraphs(stage: 60)[5, 2])
        .to eq([["affff6", "团体标准"], ["affffffffff3", "T/ABC 1-2026"]])
    end

    def group_header
      [["afff9", "ICS  "], ["afff9", "59.060.10"], ["afff9", "CCS  "],
       ["affff5", ""], ["afff9", "W11"]]
    end

    it "keeps the emblem slot between the CCS label and its value" do
      expect(paragraphs(stage: 60).first(5)).to eq(group_header)
    end
  end

  context "with an enterprise standard without an issuer" do
    let(:scope) { "enterprise" }
    let(:prefix) { "ABC" }
    let(:mandate) { "mandatory" }
    let(:identifier) { "Q/ABC 1-2026" }

    it "prints the enterprise designation and omits the issuer paragraph",
       :aggregate_failures do
      result = paragraphs(stage: 60)
      expect(result[3]).to eq(["affff6", "企业标准"])
      expect(result.map(&:first)).not_to include("affffffff5")
    end
  end
end
