require "spec_helper"
require "metanorma/html/generator"
require "tmpdir"
require "zip"
require "uniword"
require_relative "../../../lib/isodoc/gb/docx"

RSpec.describe "Drafting explanation cover" do # rubocop:disable RSpec/DescribeClass
  let(:input) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="gb">
        <bibdata type="standard">
          <title type="title-main" language="zh">棉短绒</title>
          <title type="title-main" language="en">Cotton linter</title>
          <docidentifier type="gb">GB/T 20223</docidentifier>
          <docnumber>20223</docnumber>
          <date type="published"><on>2026-12-20</on></date>
          <date type="implemented"><on>2027-07-01</on></date>
          <language>zh</language><script>Hans</script>
          <status><stage abbreviation="CD">30</stage></status>
          <ext>
            <doctype>drafting-explanation</doctype>
            <ics><code>59.060.10</code></ics><ccs>W11</ccs>
            <gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>recommended</gbmandate></gbtype>
          </ext>
        </bibdata>
        <sections><clause id="work"><title>工作简况</title><p id="text">说明。</p></clause></sections>
      </metanorma>
    XML
  end

  let(:presentation) do
    IsoDoc::Gb::PresentationXMLConvert.new({}).convert("test", input, true)
  end

  let(:xml) { Nokogiri::XML(presentation).remove_namespaces! }

  let(:html_cover) do
    model = Metanorma::Gb::Document::Root.from_xml(presentation)
    html = Metanorma::Html::Generator.generate(model)
    Nokogiri::HTML(html).at("section.title-section")
  end

  # Texts of every body paragraph in the generated DOCX, in order.
  let(:docx_texts) do
    Dir.mktmpdir("gb-drafting-explanation") do |dir|
      path = File.join(dir, "test.docx")
      IsoDoc::Gb::Docx::Adapter.new.convert(presentation, path)
      docx = Zip::File.open(path) { |zip| zip.read("word/document.xml") }
      Nokogiri::XML(docx).remove_namespaces!.xpath("//body//p")
        .map { |p| p.text.strip }.reject(&:empty?)
    end
  end

  it "renders the title, draft number and stage on the HTML cover" do
    fields = html_cover.css(".gb-cover-title, .gb-cover-docid, .gb-cover-draft")
    expect(fields.map(&:text))
      .to contain_exactly("《棉短绒》编制说明", "GB/T 20223", "（征求意见稿）")
  end

  it "omits classification and publication dates from the HTML cover" do
    expect(html_cover.css(".gb-cover-library, .gb-cover-dates")).to be_empty
  end

  it "writes the composed title in presentation XML" do
    expect(xml.at("//presentation-metadata/gb-drafting-explanation-title").text)
      .to eq("《棉短绒》编制说明")
  end

  it "localizes the doctype in presentation XML" do
    expect(xml.at("//bibdata/ext/doctype[@language='zh']").text).to eq("编制说明")
  end

  it "retains the draft number in presentation XML" do
    expect(xml.at("//bibdata/docidentifier[@type='gb']").text)
      .to eq("GB/T 20223")
  end

  it "localizes the stage in presentation XML" do
    expect(xml.at("//bibdata/status/stage[@language='zh']").text).to eq("征求意见稿")
  end

  it "renders the composed title on the DOCX cover" do
    expect(docx_texts.first(3)).to include("《棉短绒》编制说明")
  end

  it "retains the draft number on the DOCX cover" do
    expect(docx_texts.first(3)).to include("GB/T 20223")
  end

  it "renders the draft category on the DOCX cover" do
    expect(docx_texts.first(3)).to include("（征求意见稿）")
  end

  it "omits classification and publication dates from the DOCX cover" do
    expect(docx_texts.join("\n")).not_to match(/ICS|CCS|W ?11|发布|实施/)
  end

  context "with a multipart title" do
    let(:input) do
      super().sub("<ext>", <<~XML)
        <title type="title-intro" language="zh">纺织品</title>
        <title type="title-part" language="zh">试验方法</title>
        <ext><structuredidentifier><project-number part="2">20223</project-number></structuredidentifier>
      XML
    end

    it "includes all title components in the explanation title" do
      title = xml.at("//presentation-metadata/gb-drafting-explanation-title")
      expect(title.text)
        .to eq("《纺织品\u00a0棉短绒\u00a0第2部分:试验方法》编制说明")
    end

    context "with English as the document language" do
      let(:input) do
        part = '<title type="title-part" language="en">Tests</title>'
        super().sub("<language>zh</language><script>Hans</script>",
                    "<language>en</language><script>Latn</script>")
          .sub("<ext>", "#{part}<ext>")
      end

      it "writes the bare part number in the explanation title" do
        title = xml.at("//presentation-metadata/gb-drafting-explanation-title")
        expect(title.text).to include("Part 2: ")
      end
    end
  end

  context "with an explicit draft category" do
    let(:input) do
      super().sub("<ext>",
                  "<ext><draftcategory>review-discussion</draftcategory>")
    end

    it "uses the named category on the DOCX cover" do
      expect(docx_texts.first(3)).to include("（送审讨论稿）")
    end
  end

  context "when published" do
    let(:input) do
      super().sub('<stage abbreviation="CD">30</stage>',
                  '<stage abbreviation="IS">60</stage>')
    end

    # The DOCX cover has no stage label once published (card "DOCX cover:
    # drafting-explanation branch"), so it is checked on presentation XML
    # and on the HTML cover.
    it "localizes the published stage label in presentation XML" do
      expect(xml.at("//bibdata/status/stage[@language='zh']").text)
        .to eq("标准")
    end

    it "shows the published stage label on the HTML cover" do
      expect(html_cover.at(".gb-cover-draft").text).to eq("（标准）")
    end
  end

  context "with a standard" do
    let(:input) { super().sub("drafting-explanation", "standard") }

    it "does not add a drafting-explanation title to presentation XML" do
      expect(xml.at("//presentation-metadata/gb-drafting-explanation-title"))
        .to be_nil
    end

    it "keeps the standard title on the DOCX cover" do
      expect(docx_texts.first(12)).to include("棉短绒")
    end

    it "keeps the classification and dates on the DOCX cover" do
      expect(docx_texts.first(12))
        .to include("ICS 59.060.10", "2026-12-20 发布", "2027-07-01 实施")
    end

    it "keeps the CCS code on the DOCX cover" do
      expect(docx_texts.first(12)).to include("CCS W11")
    end
  end
end
