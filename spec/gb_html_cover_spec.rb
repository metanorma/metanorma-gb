# frozen_string_literal: true

# Self-contained: avoids the gem spec_helper's heavier requires.
require "bundler/setup"
require "nokogiri"
require_relative "../lib/metanorma/gb/document"
require_relative "../lib/metanorma/gb/html"
require "metanorma/html/generator"

# The GB cover of the Stage-2 HTML renderer: the SAC standard template
# page, from the typed bibdata.
RSpec.describe "Metanorma::Gb::Html::Renderer cover" do
  def cover(bibdata, sections: "<sections/>")
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" \
type="presentation" flavor="gb">
        #{bibdata}
        #{sections}
      </metanorma>
    XML
    model = Metanorma::Gb::Document::Root.from_xml(xml)
    page = Nokogiri::HTML(Metanorma::Html::Generator.generate(model))
    [page.at("section.title-section"), page]
  end

  def text_of(node)
    node&.text&.gsub(/\s+/, " ")&.strip
  end

  let(:zh_draft) do
    <<~XML
      <bibdata type="standard">
        <language current="true">zh</language>
        <script current="true">Hans</script>
        <status><stage>30</stage><stage language="zh">标准草案征求意见稿</stage></status>
        <title language="zh" type="title-main">棉短绒</title>
        <title language="en" type="title-main">Cotton linter</title>
        <docidentifier type="gb">GB/T 20223</docidentifier>
        <docnumber>20223</docnumber>
        <date type="created"><on>2026-12-05</on></date>
        <date type="published"><on>2026-12-20</on></date>
        <date type="implemented"><on>2027-07-01</on></date>
        <contributor>
          <role type="issuer"/>
          <organization><name>国家市场监督管理总局</name></organization>
        </contributor>
        <relation type="adoptedFrom">
          <description>identical</description>
          <bibitem><docidentifier>ISO 10390-1:2016</docidentifier><docidentifier scope="biblio-tag">ISO 10390-1:2016</docidentifier></bibitem>
        </relation>
        <relation type="obsoletes">
          <bibitem><docidentifier>GB/T 20223-2006</docidentifier></bibitem>
        </relation>
        <ext>
          <doctype>standard</doctype>
          <gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>recommended</gbmandate><gbtopic>basic</gbtopic></gbtype>
          <ics><code>59.060.10</code></ics>
          <ccs>W11</ccs>
          <plannumber>20190001</plannumber>
        </ext>
      </bibdata>
    XML
  end

  it "renders the SAC standard cover of a Chinese draft" do
    cover, = cover(zh_draft)
    expect(text_of(cover.at(".gb-cover-ics"))).to eq("ICS 59.060.10")
    expect(text_of(cover.at(".gb-cover-ccs"))).to eq("CCS W11")
    expect(text_of(cover.at(".gb-cover-class"))).to eq("中华人民共和国国家标准")
    expect(text_of(cover.at(".gb-cover-docid"))).to eq("GB/T 20223")
    expect(text_of(cover.at(".gb-cover-supersedes"))).to eq("代替 GB/T 20223-2006")
    expect(text_of(cover.at(".gb-cover-title"))).to eq("棉短绒")
    expect(text_of(cover.at(".gb-cover-title-other"))).to eq("Cotton linter")
    expect(text_of(cover.at(".gb-cover-relation"))).to eq("（ISO 10390-1:2016，IDT）")
    expect(text_of(cover.at(".gb-cover-draft"))).to eq("（征求意见稿）")
    expect(text_of(cover.at(".gb-cover-completion"))).to eq("（本稿完成日期：2026-12-05）")
    expect(text_of(cover.at(".gb-cover-published"))).to eq("2026-12-20 发布")
    expect(text_of(cover.at(".gb-cover-implemented"))).to eq("2027-07-01 实施")
    expect(text_of(cover.at(".gb-cover-issuer"))).to eq("国家市场监督管理总局")
  end

  it "names the stage of a draft in the document language" do
    cover, = cover(zh_draft)
    expect(text_of(cover.at(".gb-cover-stage"))).to eq("标准草案征求意见稿")
  end

  def draft_cover(lang, code, name, translation = nil)
    status = "<stage>#{code}</stage>"
    status += %(<stage language="#{lang}">#{translation}</stage>) if translation
    bibdata = <<~XML
      <bibdata type="standard">
        <language current="true">#{lang}</language>
        <status>#{status}</status>
        <ext><doctype>standard</doctype><stagename>#{name}</stagename></ext>
      </bibdata>
    XML
    cover(bibdata).first
  end

  { "40" => "Draft", "50" => "Final draft" }.each do |code, name|
    it "uses the English stage name from ext for bare stage #{code}" do
      page = draft_cover("en", code, name)
      expect(text_of(page.at(".gb-cover-stage"))).to eq(name)
    end
  end

  [
    %w[20 标准草案工作组讨论稿 工作组讨论稿 标准草案工作组讨论稿],
    %w[30 标准草案征求意见稿 征求意见稿 委员会草案],
    %w[40 标准草案送审稿 送审稿 标准草案送审稿],
    %w[50 标准草案报批稿 报批稿 标准草案报批稿],
  ].each do |code, name, category, expected|
    it "distinguishes Chinese stage #{code} from its draft category" do
      page = draft_cover("zh", code, name, category)
      lines = page.css(".gb-cover-stage, .gb-cover-draft").map(&:text)
      expect(lines).to eq([expected, "（#{category}）"])
    end
  end

  it "omits the stage name after publication" do
    cover, = cover(zh_draft.sub("<stage>30</stage>", "<stage>60</stage>"))
    expect(cover.at(".gb-cover-stage")).to be_nil
  end

  it "renders a published standard without the draft lines" do
    cover, = cover(zh_draft.sub("<stage>30</stage>", "<stage>60</stage>"))
    expect(cover.at(".gb-cover-draft")).to be_nil
    expect(cover.at(".gb-cover-completion")).to be_nil
  end

  it "names the modified relation NEQ and MOD" do
    neq = zh_draft.sub("<description>identical</description>",
                       "<description>nonequivalent</description>")
    cover, = cover(neq)
    expect(text_of(cover.at(".gb-cover-relation"))).to eq("（ISO 10390-1:2016，NEQ）")
  end

  it "renders the English cover of an English document" do
    en = zh_draft.sub('<language current="true">zh</language>',
                      '<language current="true">en</language>')
                 .sub('<script current="true">Hans</script>',
                      '<script current="true">Latn</script>')
    cover, = cover(en)
    expect(text_of(cover.at(".gb-cover-title"))).to eq("Cotton linter")
    expect(text_of(cover.at(".gb-cover-title-other"))).to eq("棉短绒")
    expect(text_of(cover.at(".gb-cover-relation"))).to eq("(ISO 10390-1:2016, IDT)")
    expect(text_of(cover.at(".gb-cover-draft"))).to eq("(Draft for comments)")
    expect(text_of(cover.at(".gb-cover-published"))).to eq("2026-12-20 Issuance Date")
    expect(text_of(cover.at(".gb-cover-implemented"))).to eq("2027-07-01 Implementation Date")
  end

  it "states the security classification when the document carries one" do
    classified = zh_draft.sub("<plannumber>20190001</plannumber>",
                              "<plannumber>20190001</plannumber>" \
                              "<security-classification>内部</security-classification>")
    cover, = cover(classified)
    expect(text_of(cover.at(".gb-cover-security"))).to eq("密级：内部")
    cover, = cover(zh_draft)
    expect(cover.at(".gb-cover-security")).to be_nil
  end

  it "names the draft category the document states over its stage" do
    stated = zh_draft.sub("<stage>30</stage>", "<stage>40</stage>")
                    .sub("<plannumber>20190001</plannumber>",
                         "<plannumber>20190001</plannumber>" \
                         "<draftcategory>review-discussion</draftcategory>")
    cover, = cover(stated)
    expect(text_of(cover.at(".gb-cover-draft"))).to eq("（送审讨论稿）")
  end

  it "names a group standard 团体标准" do
    national = "<gbscope>national</gbscope><gbprefix>GB</gbprefix>" \
               "<gbmandate>recommended</gbmandate>"
    group = zh_draft.sub(national,
                         "<gbscope>group</gbscope><gbprefix>ABC</gbprefix>" \
                         "<gbmandate>recommended</gbmandate>")
    cover, = cover(group)
    expect(text_of(cover.at(".gb-cover-class"))).to eq("团体标准")
  end

  it "falls back to the issuing bodies of the standard's scope" do
    cover, = cover(zh_draft.sub(%r{<contributor>.*?</contributor>}m, ""))
    expect(text_of(cover.at(".gb-cover-issuer"))).to include("国家标准化管理委员会")
  end

  it "carries the plain white theme and its cover stylesheet" do
    theme = Metanorma::Html::Theme.from_theme_dir(Metanorma::Gb::Html::THEME_DIR)
    expect(theme.cover_background).to eq("#ffffff")
    expect(theme.logo_slots).to be_empty
    expect(File.file?(File.join(Metanorma::Gb::Html::THEME_DIR, "custom.css"))).to be(true)
    _, page = cover(zh_draft)
    expect(page.at("style").text).to include("h1.gb-cover-title")
  end
end
