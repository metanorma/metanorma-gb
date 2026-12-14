# frozen_string_literal: true

require "bundler/setup"
require "metanorma/gb/document"
require "metanorma/gb/cover/fields"

RSpec.describe Metanorma::Gb::Cover::Fields do
  def fields(xml, language: nil)
    document = Metanorma::Gb::Document::Root.from_xml(<<~XML)
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        #{xml}
        <sections/>
      </metanorma>
    XML
    described_class.new(document.bibdata, language: language).to_h
  end

  let(:bibdata) do
    <<~XML
      <bibdata type="standard">
        <language current="true">zh</language>
        <status><stage language="zh">标准草案征求意见稿</stage><stage>30</stage></status>
        <title language="zh" type="title-main">棉　短　绒</title>
        <title language="en" type="title-main">Cotton linter</title>
        <docidentifier type="other">Other identifier</docidentifier>
        <docidentifier type="gb">GB/T 20223</docidentifier>
        <date type="created"><on>2026-12-05</on></date>
        <date type="published"><on>2026-12-20</on></date>
        <date type="implemented"><on>2027-07-01</on></date>
        <contributor>
          <role type="issuer"/>
          <organization>
            <name language="en">Issuing body</name>
            <name language="zh">发布机构</name>
          </organization>
        </contributor>
        <relation type="adoptedFrom">
          <description>identical</description>
          <bibitem><docidentifier>ISO 10390-1:2016</docidentifier></bibitem>
        </relation>
        <relation type="obsoletes">
          <bibitem>
            <docidentifier scope="biblio-tag">Duplicate</docidentifier>
            <docidentifier type="metanorma-ordinal">1</docidentifier>
            <docidentifier>GB/T 20223-2006</docidentifier>
          </bibitem>
        </relation>
        <relation type="obsoletes">
          <bibitem><docidentifier>GB/T 20223-1996</docidentifier></bibitem>
        </relation>
        <ext>
          <gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>recommended</gbmandate></gbtype>
          <ics><code>59.060.10</code></ics><ics><code>59.060</code></ics>
          <ccs>W11</ccs><ccs>W10</ccs>
          <security-classification>内部</security-classification>
        </ext>
      </bibdata>
    XML
  end

  let(:chinese_values) do
    {
      "standard_class" => "中华人民共和国国家标准",
      "issuer" => "发布机构",
      "ics" => "59.060.10, 59.060",
      "ccs" => "W11, W10",
      "doc_id" => "GB/T 20223",
      "supersedes_label" => "代替",
      "supersedes" => ["GB/T 20223-2006", "GB/T 20223-1996"],
      "security_line" => "密级：内部",
      "main_title" => "棉短绒",
      "other_title" => "Cotton linter",
      "open_paren" => "（",
      "close_paren" => "）",
      "iso_relation" => "ISO 10390-1:2016，IDT",
      "draft_category" => "征求意见稿",
      "completion_label" => "本稿完成日期：",
      "completion_date" => "2026-12-05",
      "published_date" => "2026-12-20",
      "published_label" => "发布",
      "implemented_date" => "2027-07-01",
      "implemented_label" => "实施",
    }
  end

  let(:english_values) do
    {
      "main_title" => "Cotton linter", "other_title" => "棉短绒",
      "issuer" => "Issuing body",
      "supersedes_label" => "Supercedes",
      "security_line" => "Security classification: 内部",
      "open_paren" => "(", "close_paren" => ")",
      "iso_relation" => "ISO 10390-1:2016, IDT",
      "draft_category" => "Draft for comments",
      "completion_label" => "Completion date for this manuscript: ",
      "published_label" => "Issuance Date",
      "implemented_label" => "Implementation Date"
    }
  end

  let(:published_bibdata) do
    bibdata.sub("<stage>30</stage>", "<stage>60</stage>")
      .sub("<ext>", "<ext><draftcategory>review-discussion</draftcategory>")
  end

  it "returns every cover value from typed bibdata" do
    expect(fields(bibdata)).to eq(chinese_values)
  end

  it "uses the supplied language for titles, labels, punctuation and issuer" do
    expect(fields(bibdata, language: "en")).to include(english_values)
  end

  it "defaults to the document language" do
    english = bibdata.sub('<language current="true">zh</language>',
                          '<language current="true">en</language>')
    expect(fields(english)).to eq(fields(bibdata, language: "en"))
  end

  it "returns nil for missing supersedes and security classification" do
    expect(fields('<bibdata type="standard"/>')).to include(
      "supersedes" => nil, "security_line" => nil,
    )
  end

  it "defaults to Chinese and the national standard's issuing bodies" do
    expect(fields('<bibdata type="standard"/>')).to include(
      "standard_class" => "中华人民共和国国家标准", "published_label" => "发布",
      "issuer" => a_string_including("国家标准化管理委员会")
    )
  end

  %w[doc_id main_title other_title iso_relation draft_category completion_label
     completion_date published_date implemented_date].each do |field|
    it "returns nil for missing #{field}" do
      expect(fields('<bibdata type="standard"/>')[field]).to be_nil
    end
  end

  it "uses the scope and prefix to name a group standard" do
    group = bibdata.sub("<gbscope>national</gbscope><gbprefix>GB</gbprefix>",
                        "<gbscope>group</gbscope><gbprefix>ABC</gbprefix>")
    expect(fields(group)["standard_class"]).to eq("团体标准")
  end

  it "falls back to the first document identifier" do
    xml = bibdata.sub('<docidentifier type="gb">GB/T 20223</docidentifier>', "")
    expect(fields(xml)["doc_id"]).to eq("Other identifier")
  end

  { "equivalent" => "MOD",
    "nonequivalent" => "NEQ" }.each do |description, code|
    it "reads the #{code} ISO equivalence" do
      xml = bibdata.sub("<description>identical</description>",
                        "<description>#{description}</description>")
      expect(fields(xml)["iso_relation"]).to eq("ISO 10390-1:2016，#{code}")
    end
  end

  it "ignores unrecognized ISO equivalence descriptions" do
    xml = bibdata.sub("<description>identical</description>",
                      "<description>unknown</description>")
    expect(fields(xml)["iso_relation"]).to be_nil
  end

  it "prefers the named draft category over the stage category" do
    xml = bibdata.sub("<ext>",
                      "<ext><draftcategory>review-discussion</draftcategory>")
    expect(fields(xml)["draft_category"]).to eq("送审讨论稿")
  end

  it "omits draft fields at publication even with a named draft category" do
    expect(fields(published_bibdata)).to include(
      "draft_category" => nil, "completion_label" => nil,
      "completion_date" => nil
    )
  end

  context "with alternative date types and a from date" do
    let(:alternative_dates) do
      bibdata.sub('type="created"', 'type="updated"')
        .sub('type="published"', 'type="issued"')
        .sub('type="implemented"', 'type="implementation"')
        .sub("<on>2026-12-05</on>", "<from>2026-12-05</from>")
    end

    it "reads the completion, publication and implementation dates" do
      expect(fields(alternative_dates)).to include(
        "completion_date" => "2026-12-05", "published_date" => "2026-12-20",
        "implemented_date" => "2027-07-01"
      )
    end
  end

  it "falls back to the first organization name when its language is absent" do
    xml = bibdata.sub('<name language="zh">发布机构</name>', "")
    expect(fields(xml)["issuer"]).to eq("Issuing body")
  end
end
