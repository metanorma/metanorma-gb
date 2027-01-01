# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/isodoc/gb/docx"
require "tmpdir"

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

  def indentation(text)
    indent = paragraph(text).at_xpath("w:pPr/w:ind")
    [indent&.[]("w:left"), indent&.[]("w:hanging")]
  end

  context "with a GB document converted from AsciiDoc" do
    let(:xml) do
      path = File.expand_path("../../../fixtures/gb/docx/blocks.adoc", __dir__)
      source = File.read(path)
      Dir.mktmpdir("gb-blocks") do |dir|
        Dir.chdir(dir) do
          semantic = Asciidoctor.convert(source, backend: :gb,
                                                 header_footer: true)
          IsoDoc::Gb::PresentationXMLConvert.new({})
            .convert("blocks", semantic, true)
        end
      end
    end

    it "uses a9 for single examples with and without digits in their titles" do
      expect(styles("单例。", "年度例。", "无标题例。")).to eq(%w[a9 a9 a9])
    end

    it "numbers both examples in the same clause" do
      expect(styles("第一例。", "第二例。")).to eq(%w[af2 af2])
    end

    it "keeps a styled example between the two quoted paragraphs" do
      quoted = paragraph("引文甲。")
        .xpath("self::w:p | following-sibling::w:p[position() <= 2]")
      expect(quoted.map do |para|
        [para.xpath("w:pPr/w:pStyle/@w:val").text, para.xpath(".//w:t").text]
      end).to eq([%w[a 引文甲。], %w[a9 示例：引文内例。], %w[a 引文乙。]])
    end

    it "uses 示例内容 for continuation paragraphs and keeps list and body styles" do
      expect(styles("无标题例。", "例段二。", "例内列项", "例后正文。"))
        .to eq(%w[a9 afffff5 af a])
    end

    it "distinguishes a single note from two notes in one clause" do
      expect(styles("单注。", "第一注。", "第二注。")).to eq(%w[ad ae ae])
    end

    it "keeps the template indent at each labelled ordered level",
       :aggregate_failures do
      items = %w[甲项 甲子项 甲孙项]
      expect(items.map { |text| numbering(text).first }).to eq(%w[0 0 0])
      expect(items.map { |text| indentation(text) })
        .to eq([%w[839 419], %w[1259 419], %w[1679 420]])
    end

    it "keeps the hanging indents of single and numbered note labels" do
      expect(%w[单注。 第一注。 第二注。].map { |text| indentation(text) })
        .to eq([%w[726 363], %w[811 448], %w[811 448]])
    end

    it "preserves first-line indents for example labels" do
      expect(%w[单例。 第一例。].map do |text|
        paragraph(text).at_xpath("w:pPr/w:ind/@w:firstLine")&.value
      end).to eq(%w[363 363])
    end

    it "prints only the two visible bibliography entries",
       :aggregate_failures do
      entries = body.xpath("w:p[w:pPr/w:pStyle/@w:val='afb']")
      expect(entries.size).to eq(2)
      expect(entries.map { |p| p.xpath(".//w:t").text })
        .to match([/其他/, /书/])
      expect(body.text).not_to include("隐藏")
    end
  end

  context "with a note inside a numbered example" do
    def blocks(prefix)
      <<~XML
        <example autonum="1"><fmt-name>示例1：</fmt-name>
          <p>#{prefix}首段</p>
          <note><p>#{prefix}例内注</p></note>
          <p>#{prefix}续段</p>
          <p>#{prefix}末段</p>
        </example>
      XML
    end

    %w[正文 附录].each do |prefix|
      it "resumes the example content style after the note in #{prefix}" do
        expect(styles("#{prefix}首段", "#{prefix}例内注",
                      "#{prefix}续段", "#{prefix}末段"))
          .to eq(%w[af2 ad afffff5 afffff5])
      end
    end
  end

  context "with a number only in the formatted label" do
    def blocks(prefix)
      <<~XML
        <note><fmt-name><span class="fmt-caption-label">注<semx element="autonum">一</semx></span></fmt-name>
          <p>#{prefix}标号</p></note>
        <example autonum=""><fmt-name><semx element="autonum"/><semx element="name">2020年计算</semx></fmt-name>
          <p>#{prefix}空标号</p></example>
      XML
    end

    it "uses only non-empty autonum elements, including inside a span" do
      expect(styles("正文标号", "正文空标号")).to eq(%w[ae a9])
    end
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

  context "with formulas, a quotation and a warning" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <sections><clause><title>范围</title>
            <formula id="eq"><fmt-name><span class="fmt-caption-label">（1）</span></fmt-name>
              <stem>原式</stem><fmt-stem type="MathML"><semx element="stem">
                <math xmlns="http://www.w3.org/1998/Math/MathML"><mi>x</mi><mo>=</mo><mn>2</mn></math>
              </semx></fmt-stem>
              <p>式中</p><key><dl><dt>x</dt><dd><p>长度</p></dd></dl></key>
            </formula>
            <quote id="q"><author>作者</author><p>引文<em>一</em></p><p>引文二</p>
              <attribution><p>—— <semx element="author">作者</semx></p></attribution>
            </quote>
            <admonition id="warning" type="warning"><name>原标题</name>
              <fmt-name><span class="fmt-caption-label">警告</span><span class="fmt-label-delim"> — </span></fmt-name>
              <p>切断<strong>电源</strong>。</p>
              <ul><li><p>检查设备。</p></li></ul>
              <p>继续操作。</p>
            </admonition>
            <p>后文</p>
          </clause></sections>
          <annex><title>试验</title>
            <formula><fmt-name>（A.1）</fmt-name><stem>y = 3</stem></formula>
            <formula unnumbered="true"><stem type="AsciiMath"><asciimath>z = 4</asciimath></stem></formula>
          </annex>
        </metanorma>
      XML
    end

    it "places the native equation and label at the two TCS tab stops",
       :aggregate_failures do
      equation = body.at_xpath("w:p[w:bookmarkStart/@w:name='eq']")
      expect(equation.xpath(".//m:oMath//m:t").text).to eq("x=2")
      parts = equation.xpath(".//w:tab | .//m:t | .//w:t")
      expect(parts.map { |part| part.name == "tab" ? "\t" : part.text }.join)
        .to eq("\tx=2\t（1）")
    end

    it "styles the equation, description and symbol key", :aggregate_failures do
      expect(styles("（1）", "式中", "x", "长度")).to eq(%w[afffff0 a a a])
      expect(body.xpath("w:tbl//w:t").map(&:text)).to eq(%w[x 长度])
    end

    it "keeps text formulas and the annex number in their annex styles" do
      expect(body.xpath("w:p").to_a.last(2).map do |para|
        [para.at_xpath("w:pPr/w:pStyle/@w:val").value,
         para.xpath(".//w:t").text]
      end).to eq([["affe", "y = 3（A.1）"], ["affd", "z = 4"]])
    end

    it "keeps the quote, attribution and warning blocks in order" do
      paragraphs = body.xpath("w:p[preceding-sibling::w:tbl]")
      expect(paragraphs.first(7).map { |para| para.xpath(".//w:t").text })
        .to eq(["引文一", "引文二", "—— 作者", "警告 — 切断电源。",
                "检查设备。", "继续操作。", "后文"])
    end

    it "uses body text for quotes and warnings and the TCS list style inside" do
      expect(styles("引文", "引文二", "作者", "切断", "检查设备。", "继续操作。"))
        .to eq(%w[a a a a a5 a])
    end

    it "keeps the block anchors and inline formatting",
       :aggregate_failures do
      expect(%w[引文 切断].map do |text|
        paragraph(text).xpath("w:bookmarkStart/@w:name").text
      end).to eq(%w[q warning])
      expect(body.xpath(".//w:r[w:rPr/w:i]/w:t").text).to eq("一")
      expect(body.xpath(".//w:r[w:rPr/w:b]/w:t").text).to eq("电源")
    end
  end

  context "with an untitled admonition starting with a quotation" do
    def blocks(prefix)
      <<~XML
        <admonition id="tip#{prefix}" type="tip">
          <quote><p>#{prefix}提示</p></quote>
          <p>#{prefix}说明</p>
        </admonition>
      XML
    end

    it "anchors the first block without adding an empty title paragraph" do
      tips = body.xpath("w:p[w:bookmarkStart[starts-with(@w:name, 'tip')]]")
      expect(tips.map { |para| para.xpath(".//w:t").text })
        .to eq(%w[正文提示 附录提示])
    end
  end

  context "with a formula and a quotation inside a table cell" do
    def blocks(prefix)
      <<~XML
        <table><tbody><tr><td>
          <formula><fmt-name>（1）</fmt-name><stem>#{prefix}公式</stem></formula>
          <quote><p>#{prefix}引文</p><attribution><p>作者</p></attribution></quote>
        </td></tr></tbody></table>
      XML
    end

    it "uses the same equation styles and separate attribution paragraphs" do
      expect(body.xpath("w:tbl//w:p").map do |para|
        [para.at_xpath("w:pPr/w:pStyle/@w:val").value,
         para.xpath(".//w:t").text]
      end).to eq([%w[afffff0 正文公式（1）], %w[a 正文引文], %w[a 作者],
                  %w[affe 附录公式（1）], %w[a 附录引文], %w[a 作者]])
    end
  end

  context "with paragraphs and lists in a figure" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <annex><title>算法</title>
            <figure><fmt-name>计算流程</fmt-name>
              <p>输入</p>
              <ul><li><p>测量值</p></li></ul>
              <p>步骤</p>
              <ol><li><p>计算平均值</p></li></ol>
              <p>输出</p>
            </figure>
          </annex>
        </metanorma>
      XML
    end

    it "renders each block once in source order before the caption" do
      expect(body.xpath("w:p//w:t").map(&:text))
        .to eq(%w[算法 输入 测量值 步骤 计算平均值 输出 计算流程])
    end
  end

  context "with sourcecode in a figure" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <sections><clause><title>范围</title>
            <figure><fmt-name>程序图</fmt-name>
              <p>输入</p>
              <sourcecode><body>原文</body><fmt-sourcecode>if x:\n  print(x)</fmt-sourcecode></sourcecode>
              <p>输出</p>
            </figure>
          </clause></sections>
        </metanorma>
      XML
    end

    it "keeps the formatted code once, with line breaks, before the caption" do
      expect(body.xpath("w:p//w:t | w:p//w:br").map do |node|
        node.name == "br" ? "\n" : node.text
      end).to eq(["范围", "输入", "if x:", "\n", "  print(x)", "输出", "程序图"])
    end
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

  context "with direct text in table-cell examples" do
    def blocks(prefix)
      <<~XML
        <table><tbody><tr>
          <td><example>#{prefix}直接示例</example></td>
          <td><example autonum="1"><fmt-name>示例1：</fmt-name>#{prefix}编号示例</example></td>
        </tr></tbody></table>
      XML
    end

    it "keeps the text in the styled label paragraph", :aggregate_failures do
      paragraphs = body.xpath("w:tbl/w:tr/w:tc/w:p")
      expect(paragraphs.map { |p| p.xpath(".//w:t").text })
        .to eq(%w[正文直接示例 示例1：正文编号示例 附录直接示例 示例1：附录编号示例])
      expect(styles("正文直接示例", "正文编号示例", "附录直接示例", "附录编号示例"))
        .to eq(%w[a9 af2 a9 af2])
    end
  end

  context "with captioned sourcecode in a table cell" do
    def blocks(prefix)
      <<~XML
        <table><tbody><tr><td>
          <sourcecode><name>原题</name><fmt-name>#{prefix}代码标题</fmt-name>
            <body>#{prefix}代码</body></sourcecode>
          <sourcecode><name>#{prefix}原题</name>print(x)</sourcecode>
          <p>后文</p>
        </td></tr></tbody></table>
      XML
    end

    it "prints each code block and caption once in the cell and continues" do
      expect(body.xpath("w:tbl/w:tr/w:tc/w:p//w:t").map(&:text))
        .to eq(%w[正文代码 正文代码标题 print(x) 正文原题 后文
                  附录代码 附录代码标题 print(x) 附录原题 后文])
    end

    it "uses figure styles without renumbering formatted captions",
       :aggregate_failures do
      expect(styles("正文代码", "正文代码标题", "正文原题",
                    "附录代码", "附录代码标题", "附录原题"))
        .to eq(%w[a afffff1 afffff1 a afff5 afff5])
      expect(numbering("正文代码标题").first).to eq("0")
    end
  end

  context "with table footnotes" do
    def table_xml(location, formatted)
      target = ' target="fn-body"' if formatted
      note = %(<fn reference="a"#{target}><p>脚注</p></fn>)
      caption = "<name>表题#{note}</name>" if location == :caption
      cell = "单元格"
      cell += note if location == :cell
      cell = "<p>#{cell}#{note}</p>" if location == :paragraph
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <sections><clause><title>范围</title>
            <table>#{caption}<tbody><tr><td>#{cell}</td></tr></tbody>
              #{footnote_container if formatted}
            </table>
            <p>表后正文</p>
          </clause></sections>
        </metanorma>
      XML
    end

    def footnote_container
      <<~XML
        <fmt-footnote-container>
          <fmt-fn-body id="fn-body" reference="a">
            <semx element="fn"><p>脚注</p></semx>
          </fmt-fn-body>
        </fmt-footnote-container>
      XML
    end

    locations = %i[cell paragraph caption]
    locations.product([false, true]).each do |location, formatted|
      container = formatted ? "with" : "without"
      context "with a #{location} reference #{container} a container" do
        let(:xml) { table_xml(location, formatted) }

        it "renders one labelled footnote in the final row and continues",
           :aggregate_failures do
          rows = body.xpath("w:tbl/w:tr")
          expect(rows.size).to eq(2)
          expect(rows.last.xpath(".//w:t").text).to eq("a 脚注")
          expect(styles("脚注", "表后正文")).to eq(%w[affffa a])
          expect(numbering("脚注").first).to eq("0")
        end
      end
    end
  end

  it "styles the bibliography heading and entry after the annex" do
    expect(styles("参考文献", "文献一", "文献说明")).to eq(%w[afc afb a])
  end

  it "keeps the bibliography entry style in body and annex clauses" do
    expect(styles("正文文献", "附录文献")).to eq(%w[afb afb])
  end
end
