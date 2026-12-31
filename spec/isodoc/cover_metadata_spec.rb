require "spec_helper"

# The card groups cover field checks in this dedicated spec file.
RSpec.describe Metanorma::Gb::Presentation::XMLConvert do # rubocop:disable RSpec/SpecFilePathFormat
  def fields(bibdata)
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="gb">
        #{bibdata}
        <sections/>
      </metanorma>
    XML
    output = described_class.new({}).convert("test", input,
                                             true)
    Nokogiri::XML(output).remove_namespaces!
      .xpath("//metanorma-extension/presentation-metadata/*")
      .to_h { |node| [node.name, node.text] }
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
          <draftcategory>review-discussion</draftcategory>
          <security-classification>内部</security-classification>
        </ext>
      </bibdata>
    XML
  end

  let(:chinese_fields) do
    {
      "gb-standard-class" => "中华人民共和国国家标准",
      "gb-issuer" => "国家市场监督管理总局",
      "gb-security-line" => "密级：内部",
      "gb-draft-category" => "送审讨论稿",
      "gb-completion-label" => "本稿完成日期：",
      "gb-iso-relation" => "ISO 10390-1:2016，IDT",
      "gb-supersedes-label" => "代替",
      "gb-labelled-publisheddate" => "2026-12-20 发布",
      "gb-labelled-implementeddate" => "2027-07-01 实施",
    }
  end

  let(:english_fields) do
    {
      "gb-issuer" => "Agency & Board",
      "gb-security-line" => "Security classification: 内部",
      "gb-draft-category" => "Draft for comments",
      "gb-completion-label" => "Completion date for this manuscript: ",
      "gb-iso-relation" => "ISO 10390-1:2016, IDT",
      "gb-labelled-publisheddate" => "2026-12-20 Issuance Date",
      "gb-labelled-implementeddate" => "2027-07-01 Implementation Date",
    }
  end
  let(:english_draft) do
    zh_draft.sub(">zh</language>", ">en</language>")
      .sub(">Hans</script>", ">Latn</script>")
      .sub("<draftcategory>review-discussion</draftcategory>", "")
      .sub("<name>国家市场监督管理总局</name>",
           '<name language="zh">国家市场监督管理总局</name>' \
           '<name language="en">Agency &amp; Board</name>')
  end

  it "writes the Chinese cover fields with the HTML cover wording" do
    expect(fields(zh_draft)).to include(chinese_fields)
  end

  it "omits draft fields at publication" do
    result = fields(zh_draft.sub("<stage>30</stage>", "<stage>60</stage>"))
    expect(result.keys).not_to include("gb-draft-category",
                                       "gb-completion-label")
  end

  it "omits the security line without a classification" do
    expect(fields(zh_draft.sub(
                    "<security-classification>内部</security-classification>", ""
                  )))
      .not_to have_key("gb-security-line")
  end

  it "uses the stage category and agency fallback when not named" do
    input = zh_draft.sub("<draftcategory>review-discussion</draftcategory>", "")
      .sub(%r{<contributor>.*?</contributor>}m, "")
    result = fields(input)
    expect(result).to include("gb-draft-category" => "征求意见稿",
                              "gb-issuer" => include("国家标准化管理委员会"))
  end

  it "localizes English fields and selects the English issuer name" do
    expect(fields(english_draft)).to include(english_fields)
  end

  { "equivalent" => "MOD",
    "nonequivalent" => "NEQ" }.each do |description, code|
    it "writes the #{code} adoption relation" do
      input = zh_draft.sub("<description>identical</description>",
                           "<description>#{description}</description>")
      expect(fields(input)["gb-iso-relation"]).to eq("ISO 10390-1:2016，#{code}")
    end
  end
end
