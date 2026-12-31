# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require_relative "../../lib/metanorma/gb/html"
require "metanorma/html/generator"

# The task requires this integration spec at spec/isodoc/pdf_cover_spec.rb.
# rubocop:disable RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::PdfConvert do
  # rubocop:enable RSpec/SpecFilePathFormat
  let(:directory) { Dir.mktmpdir("gb-pdf-cover") }
  let(:cover) do
    fo = Nokogiri::XML(File.read("#{output}.fo.xml"))
    fo.at_xpath("//fo:page-sequence[@master-reference='cover']",
                "fo" => "http://www.w3.org/1999/XSL/Format")
  end
  let(:document_xml) { national_draft }
  let(:presentation_xml) do
    Metanorma::Gb::Presentation::XMLConvert.new({}).convert(input, document_xml,
                                                       true)
  end
  let(:html_cover) do
    model = Metanorma::Gb::Document::Root.from_xml(presentation_xml)
    Nokogiri::HTML(Metanorma::Html::Generator.generate(model))
      .at("section.gb-cover")
  end

  def kind_fixtures
    {
      "national" => ["GB", "GB/T 20223", nil, "gb"],
      "sector" => ["LS", "LS/T 1001", "国家粮食局", nil],
      "professional" => ["JJF", "JJF 1001", "国家计量局", "jjf"],
      "local" => ["81", "DB81/T 1001", "地方标准发布机构", "db"],
      "enterprise" => ["Q/ABC", "Q/ABC 1001", "示例企业", nil],
      "group" => ["T/ABC", "T/ABC 1001", "示例协会", nil],
    }
  end

  def input
    File.join(directory, "draft.presentation.xml")
  end

  def output
    File.join(directory, "draft.pdf")
  end

  def cover_text
    cover.text
  end

  def national_draft
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="gb">
        <bibdata type="standard">
          <title language="zh" type="title-main">棉短绒</title>
          <title language="en" type="title-main">Cotton linter</title>
          <docidentifier type="gb">GB/T 20223</docidentifier>
          <date type="created"><on>2026-12-05</on></date>
          <version><revision-date>2026-11-01</revision-date></version>
          <date type="issued"><on>2026-12-20</on></date>
          <date type="implemented"><on>2027-07-01</on></date>
          <language current="true">zh</language>
          <script current="true">Hans</script>
          <status><stage abbreviation="征求意见稿">30</stage></status>
          <contributor>
            <role type="issuer"/>
            <organization><name>国家市场监督管理总局</name></organization>
          </contributor>
          <relation type="obsoletes">
            <bibitem>
              <docidentifier>GB/T 20223-2006</docidentifier>
              <docidentifier scope="biblio-tag">GB/T 20223-2006</docidentifier>
            </bibitem>
          </relation>
          <relation type="adoptedFrom">
            <description>identical</description>
            <bibitem><docidentifier>ISO 10390-1:2016</docidentifier></bibitem>
          </relation>
          <ext>
            <doctype>standard</doctype>
            <gbtype>
              <gbscope>national</gbscope>
              <gbprefix>GB</gbprefix>
              <gbmandate>recommended</gbmandate>
              <gbtopic>basic</gbtopic>
            </gbtype>
            <ics><code>59.060.10</code></ics>
            <ccs>W11</ccs>
            <security-classification>内部</security-classification>
            <draftcategory>review-discussion</draftcategory>
          </ext>
        </bibdata>
        <boilerplate>
          <legal-statement>
            <p id="patent-notice">提交反馈意见时，请将您知道的相关专利连同支持性文件一并附上。</p>
          </legal-statement>
        </boilerplate>
        <sections>
          <clause id="scope"><title>1 范围</title><p id="scope-text">本文件规定棉短绒的要求。</p></clause>
        </sections>
      </metanorma>
    XML
  end

  before do
    # Retain the real renderer's FO, independently of PDF font encoding.
    allow(Mn2pdf).to receive(:convert).and_wrap_original do |convert, *args|
      args.last["--debug"] = ""
      convert.call(*args)
    end
    described_class.new({}).convert(input, presentation_xml, false, output)
  end

  after { FileUtils.remove_entry(directory) }

  it "renders a national draft's cover fields", :aggregate_failures do
    expect(File.binread(output, 5)).to eq("%PDF-")
    expect(cover_text).to include("GB/T 20223", "棉短绒", "Cotton linter",
                                  "2026-12-20 发布", "2027-07-01 实施",
                                  "送审讨论稿")
  end

  it "leaves the back of the cover blank before the preface" do
    verso = cover.at_xpath("./fo:flow/fo:block[@break-after='page']/" \
                           "following-sibling::fo:block[last()]",
                           "fo" => "http://www.w3.org/1999/XSL/Format")
    expect(verso).to have_attributes(text: "\u00a0")
  end

  it "renders the English main title without a leading delimiter" do
    title = cover.at_xpath(".//fo:block[contains(text(), 'Cotton linter')]",
                           "fo" => "http://www.w3.org/1999/XSL/Format")
    expect(title.text).to eq("Cotton linter")
  end

  context "with an English introductory title" do
    let(:document_xml) do
      national_draft.sub("<bibdata type=\"standard\">", <<~XML)
        <bibdata type="standard">
          <title language="en" type="title-intro">Textiles</title>
      XML
    end

    it "separates the introductory and main titles with an em dash" do
      title = cover.at_xpath(".//fo:block[contains(text(), 'Cotton linter')]",
                             "fo" => "http://www.w3.org/1999/XSL/Format")
      expect(title.text).to eq("Textiles — Cotton linter")
    end
  end

  def ordered_cover_fields
    [
      "ICS 59.060.10", "CCS W11", "密级：内部", "gb-emblem-gb",
      "中华人民共和国国家标准", "GB/T 20223", "代替 GB/T 20223-2006",
      "棉短绒", "Cotton linter", "（ISO 10390-1:2016，IDT）",
      "（送审讨论稿）", "（本稿完成日期：2026-12-05）",
      "提交反馈意见时", "2026-12-20 发布", "2027-07-01 实施",
      "国家市场监督管理总局"
    ]
  end

  it "puts the SET 2025 fields in cover order" do
    pattern = ordered_cover_fields.map { |s| Regexp.escape(s) }.join(".*")
    expect(cover_text).to match(Regexp.new(pattern, Regexp::MULTILINE))
  end

  it "uses the HTML security, draft category and completion wording" do
    %w[security draft completion].each do |field|
      text = html_cover.at(".gb-cover-#{field}").text.strip
      expect(cover_text).to include(text)
    end
  end

  it "omits old labels and duplicate superseded identifiers",
     :aggregate_failures do
    expect(cover_text).not_to include("部分代替", "征求意见稿", "2026-11-01")
    expect(cover_text.scan("GB/T 20223-2006").size).to eq(1)
  end

  it "aligns the security classification at the top right" do
    security = cover.at_xpath(".//fo:table-row/fo:table-cell[2]//fo:block" \
                              "[text()='密级：内部']",
                              "fo" => "http://www.w3.org/1999/XSL/Format")
    expect(security.parent["text-align"]).to eq("right")
  end

  context "with multiple library codes" do
    let(:document_xml) do
      national_draft
        .sub("</ics>", "</ics><ics><code>13.020</code></ics>")
        .sub("</ccs>", "</ccs><ccs>A01</ccs>")
    end

    it "lists all ICS and CCS codes as on the HTML cover",
       :aggregate_failures do
      %w[ics ccs].each do |kind|
        html_line = html_cover.at(".gb-cover-#{kind}").text.strip
        expect(cover_text).to include(html_line)
      end
    end
  end

  def multipart_titles
    ["粮油检验 — 棉短绒 — 大米",
     "Cereals and pulses — Cotton linter — Rice"]
  end

  def html_titles
    html_cover.css(".gb-cover-title, .gb-cover-title-other")
      .map { |node| node.text.strip }
  end

  def body_title
    cover.document.at_xpath(
      "//fo:page-sequence[@master-reference='document']/" \
      "fo:flow/fo:block[1]/fo:block[1]",
      "fo" => "http://www.w3.org/1999/XSL/Format",
    ).text
  end

  %w[zh en].each do |language|
    context "with multipart titles in a #{language} document" do
      let(:document_xml) do
        script = language == "zh" ? "Hans" : "Latn"
        national_draft
          .sub('<language current="true">zh</language>',
               "<language current='true'>#{language}</language>")
          .sub('<script current="true">Hans</script>',
               "<script current='true'>#{script}</script>")
          .sub("<ext>", '<ext><structuredidentifier><project-number part="1">' \
                        "20223</project-number></structuredidentifier>")
          .sub('<bibdata type="standard">', <<~XML)
            <bibdata type="standard">
              <title language="zh" type="title-intro">粮油检验</title>
              <title language="zh" type="title-part">大米</title>
              <title language="en" type="title-intro">Cereals and pulses</title>
              <title language="en" type="title-part">Rice</title>
          XML
      end

      it "matches the HTML titles without part labels", :aggregate_failures do
        expect(html_titles).to match_array(multipart_titles)
        expect(cover_text).to include(*multipart_titles)
        expect(cover_text).not_to include("Part.sg", "Part 1:", "第 1 部分:")
        expect(body_title).to eq(html_cover.at(".gb-cover-title").text.strip)
      end
    end
  end

  context "with a published standard" do
    let(:document_xml) { national_draft.sub(">30</stage>", ">60</stage>") }

    it "omits the draft category and completion date", :aggregate_failures do
      expect(cover_text).to include("棉短绒", "2026-12-20 发布")
      expect(cover_text).not_to include("送审讨论稿", "征求意见稿",
                                        "本稿完成日期", "2026-12-05", "2026-11-01")
    end
  end

  { "equivalent" => "MOD",
    "nonequivalent" => "NEQ" }.each do |description, code|
    context "with a #{code} adoption" do
      let(:document_xml) do
        national_draft.sub("<description>identical</description>",
                           "<description>#{description}</description>")
      end

      it "uses the computed adoption relation", :aggregate_failures do
        expect(cover_text).to include("（ISO 10390-1:2016，#{code}）")
        expect(cover_text).not_to include("IDT")
      end
    end
  end

  context "without optional cover values" do
    let(:presentation_xml) do
      xml = Nokogiri::XML(super())
      xml.xpath(
        "//*[local-name()='presentation-metadata']/* | " \
        "//*[local-name()='bibdata']/*[local-name()='date' or " \
        "local-name()='relation' or local-name()='title' or " \
        "local-name()='docidentifier'] | " \
        "//*[local-name()='ext']/*[local-name()='ics' or " \
        "local-name()='ccs'] | " \
        "//*[local-name()='legal-statement']",
      ).remove
      xml.to_xml
    end

    it "omits missing lines without dangling labels or parentheses" do
      expect(cover_text).not_to match(
        /ICS|CCS|密级|国家标准|代替|棉短绒|Cotton|ISO|稿|发布|实施|总局|[()（）]/,
      )
    end
  end

  context "with a completion label but no completion date" do
    let(:document_xml) do
      national_draft.sub('<date type="created"><on>2026-12-05</on></date>', "")
    end

    it "does not substitute the revision date", :aggregate_failures do
      expect(cover_text).to include("送审讨论稿")
      expect(cover_text).not_to include("本稿完成日期", "2026-11-01")
    end
  end

  it "carries the renamed national emblem title into the cover FO" do
    expect(cover_text).to include("gb-emblem-gb")
  end

  def expect_html_cover_fields
    %w[class docid issuer].each do |field|
      text = html_cover.at(".gb-cover-#{field}").text.strip
      expect(text).not_to be_empty
      expect(cover_text).to include(text)
    end
  end

  def expect_cover_mark(prefix, emblem)
    if emblem
      titles = cover.xpath(".//svg:title",
                           "svg" => "http://www.w3.org/2000/svg").map(&:text)
      expect(titles).to include("gb-emblem-#{emblem}")
    else
      mark = cover.at_xpath(".//fo:inline[@font-size='36pt']",
                            "fo" => "http://www.w3.org/1999/XSL/Format")
      expect(mark&.text).to eq(prefix)
    end
  end

  Metanorma::Gb::Scopes::ALL.each do |kind|
    context "with a #{kind} standard" do
      let(:document_xml) do
        prefix, identifier, issuer = kind_fixtures.fetch(kind)
        xml = Nokogiri::XML(national_draft)
        ns = { "mn" => "https://www.metanorma.org/ns/standoc" }
        xml.at_xpath("//mn:gbscope", ns).content = kind
        xml.at_xpath("//mn:gbprefix", ns).content = prefix
        xml.at_xpath("//mn:bibdata/mn:docidentifier", ns).content = identifier
        contributor = xml.at_xpath("//mn:contributor", ns)
        if issuer
          contributor.at_xpath(".//mn:name", ns).content = issuer
        else
          contributor.remove
        end
        xml.to_xml
      end

      it "matches the HTML class, identifier and issuer and renders its mark",
         :aggregate_failures do
        expect(File.binread(output, 5)).to eq("%PDF-")
        prefix, identifier, _, emblem = kind_fixtures.fetch(kind)
        expect_html_cover_fields
        expect(html_cover.at(".gb-cover-docid").text.strip).to eq(identifier)
        expect_cover_mark(prefix, emblem)
      end
    end
  end
end
