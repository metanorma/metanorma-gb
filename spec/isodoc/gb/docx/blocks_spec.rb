# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/isodoc/gb/docx"

RSpec.describe IsoDoc::Gb::Docx::Walker do # rubocop:disable RSpec/SpecFilePathFormat
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <sections><clause><title>范围</title>#{blocks('正文')}</clause></sections>
        <annex><title>试验</title>
          <clause><title>步骤</title>#{blocks('附录')}</clause>
        </annex>
        <bibliography>
          <references normative="false"><title>参考文献</title>
            <bibitem id="ref"><biblio-tag>[1]</biblio-tag>
              <formattedref>文献一</formattedref><note>文献说明</note>
            </bibitem>
          </references>
        </bibliography>
      </metanorma>
    XML
  end
  let(:body) do
    root = IsoDoc::Gb::Docx::Model::Root.from_xml(xml)
    doc = described_class.new.walk(root, Uniword::Builder::DocumentBuilder.new)
    Nokogiri::XML(doc.model.to_xml).at_xpath("//w:body")
  end

  def blocks(prefix)
    <<~XML
      <note><fmt-name>注：</fmt-name><p>#{prefix}注</p></note>
      <example><fmt-name>示例：</fmt-name><p>#{prefix}示例</p></example>
      <note><fmt-name>注<semx element="autonum">1</semx>：</fmt-name><p>#{prefix}编号注</p></note>
      <example autonum="1"><fmt-name>示例1：</fmt-name><p>#{prefix}编号示例</p></example>
      <ol>
        <li><p>#{prefix}字母项</p>
          <ol><li><p>#{prefix}数字项</p></li></ol>
        </li>
        <li><fmt-name>b)</fmt-name><p>#{prefix}带标号项</p></li>
      </ol>
      <ul><li><p>#{prefix}破折号项</p>
        <ul><li><p>#{prefix}圆点项</p></li></ul>
      </li></ul>
      <table><fmt-name>#{prefix}表</fmt-name>
        <tbody><tr>
          <td>#{prefix}单元格</td>
          <td><ol><li><p>#{prefix}表内项</p></li></ol>
            <note><p>#{prefix}表内注</p></note></td>
        </tr></tbody>
      </table>
      <figure><fmt-name>#{prefix}图</fmt-name><p>#{prefix}图文</p>
        <figure><name>#{prefix}子图</name></figure>
      </figure>
      <references normative="false">
        <bibitem><biblio-tag>[1]</biblio-tag><formattedref>#{prefix}文献</formattedref></bibitem>
      </references>
    XML
  end

  def paragraph(text)
    body.at_xpath(".//w:p[.//w:t='#{text}']")
  end

  def styles(*texts)
    texts.map { |text| paragraph(text).at_xpath("w:pPr/w:pStyle/@w:val").value }
  end

  def numbering(text)
    properties = paragraph(text).at_xpath("w:pPr/w:numPr")
    %w[numId ilvl].map { |key| properties.at_xpath("w:#{key}/@w:val").value }
  end

  %w[正文 附录].each do |prefix|
    it "styles single and numbered notes and examples in #{prefix}" do
      labels = %w[注 编号注 示例 编号示例].freeze.map { |item| prefix + item }
      expect(styles(*labels)).to eq(%w[ad ae a9 af2])
    end

    it "uses both ordered and unordered list levels in #{prefix}" do
      items = %w[字母项 数字项 破折号项 圆点项].freeze.map { |item| prefix + item }
      expected = prefix == "正文" ? %w[af aa a5 a6] : %w[afffb afff1 a5 a6]
      expect(styles(*items)).to eq(expected)
    end

    it "uses the TCS numbering families and levels in #{prefix}" do
      ordered = prefix == "正文" ? "10" : "16"
      items = %w[字母项 数字项 破折号项 圆点项].freeze.map { |item| prefix + item }
      expect(items.map { |item| numbering(item) })
        .to eq([[ordered, "0"], [ordered, "1"], %w[8 0], %w[8 1]])
    end
  end

  it "keeps presentation labels without a second number from Word" do
    labels = %w[正文编号注 正文编号示例 正文带标号项 正文表 正文图]
    expect(labels.map do |text|
      [paragraph(text).xpath(".//w:t").text, numbering(text).first]
    end).to eq([%w[注1：正文编号注 0], %w[示例1：正文编号示例 0],
                %w[b)正文带标号项 0], %w[正文表 0], %w[正文图 0]])
  end

  it "switches both captions to their annex styles inside an annex clause" do
    expect(styles("正文表", "正文图", "正文子图", "附录表", "附录图", "附录子图"))
      .to eq(%w[afffff afffff1 afffff1 affa afff5 afff5])
  end

  it "preserves table cells and figure content" do
    expect(body.xpath(".//w:t").map(&:text))
      .to include("正文单元格", "附录单元格", "正文图文", "附录图文")
  end

  context "with literal figures" do
    def blocks(prefix)
      <<~XML
        <figure><fmt-name>#{prefix}图</fmt-name>
          <pre>#{prefix}输入
          输出</pre>
        </figure>
      XML
    end

    it "styles literal text and captions in the body and annex" do
      expect(styles("正文输入", "正文图", "附录输入", "附录图"))
        .to eq(%w[a afffff1 a afff5])
    end

    it "preserves the line break and indentation above the caption" do
      literal = paragraph("正文图").at_xpath("preceding-sibling::w:p[1]")
      expect(literal.xpath(".//w:t | .//w:br").map do |node|
        node.name == "br" ? "\n" : node.text
      end).to eq(["正文输入", "\n", "  输出"])
    end
  end

  it "applies the same block styles inside table cells" do
    expect(styles("正文表内项", "正文表内注", "附录表内项", "附录表内注"))
      .to eq(%w[af ad afffb ad])
  end

  it "styles the bibliography heading and entry after the annex" do
    expect(styles("参考文献", "文献一", "文献说明")).to eq(%w[afc afb a])
  end

  it "keeps the bibliography entry style in body and annex clauses" do
    expect(styles("正文文献", "附录文献")).to eq(%w[afb afb])
  end
end
