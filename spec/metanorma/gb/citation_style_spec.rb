require "spec_helper"

RSpec.describe Metanorma::Gb::CitationStyle do
  def render(lang, xml)
    renderer = described_class.new(language: lang,
                                   script: lang == "zh" ? "Hans" : "Latn",
                                   i18nhash: {})
    model = Relaton::Bib::Bibitem.from_xml(xml)
    renderer.render_all([model])[model.id][:formattedref]
  end

  def convert_references(*bibitems)
    xml = <<~XML
      <gb-standard xmlns="https://www.metanorma.org/ns/standoc" type="semantic">
        <bibdata><language>zh</language><script>Hans</script></bibdata>
        <bibliography><references id="_" normative="false" obligation="informative">
          <title>参考文献</title>
          #{bibitems.join("\n")}
        </references></bibliography>
      </gb-standard>
    XML
    out = Nokogiri::XML(Metanorma::Gb::Presentation::XMLConvert.new({})
      .convert("test", xml, true))
    out.remove_namespaces!
    out.xpath("//references/bibitem/formattedref").map(&:text)
  end

  let(:standard) do
    <<~XML
      <bibitem id="s1" type="standard">
        <title format="text/plain" language="zh" script="Hans">标准化工作指南 第1部分：标准化和相关活动的通用术语</title>
        <docidentifier type="GB">GB/T 20000.1—2014</docidentifier>
        <date type="published"><on>2014-12-05</on></date>
        <contributor><role type="publisher"/><organization><name>中国标准出版社</name></organization></contributor>
        <place><city>北京</city></place>
        <language>zh</language><script>Hans</script>
      </bibitem>
    XML
  end

  let(:monograph) do
    <<~XML
      <bibitem id="b1" type="book">
        <contributor><role type="author"/><person><name><completename language="zh" script="Hans">陈登原</completename></name></person></contributor>
        <title format="text/plain" language="zh" script="Hans">国史旧闻</title>
        <edition>2</edition>
        <date type="published"><on>2000</on></date>
        <contributor><role type="publisher"/><organization><name>中华书局</name></organization></contributor>
        <place><city>北京</city></place>
        <extent><locality type="page"><referenceFrom>29</referenceFrom></locality></extent>
        <language>zh</language><script>Hans</script>
      </bibitem>
    XML
  end

  let(:article) do
    <<~XML
      <bibitem id="a1" type="article">
        <contributor><role type="author"/><person><name><completename language="zh" script="Hans">袁训来</completename></name></person></contributor>
        <contributor><role type="author"/><person><name><completename language="zh" script="Hans">陈哲</completename></name></person></contributor>
        <contributor><role type="author"/><person><name><completename language="zh" script="Hans">肖书海</completename></name></person></contributor>
        <contributor><role type="author"/><person><name><completename language="zh" script="Hans">周传明</completename></name></person></contributor>
        <title format="text/plain" language="zh" script="Hans">蓝田生物群: 一个认识多细胞生物起源和早期演化的新窗口</title>
        <series type="journal"><title format="text/plain" language="zh" script="Hans">科学通报</title></series>
        <date type="published"><on>2012</on></date>
        <extent><locality type="volume"><referenceFrom>57</referenceFrom></locality><locality type="issue"><referenceFrom>34</referenceFrom></locality></extent>
        <extent><locality type="page"><referenceFrom>3219</referenceFrom><referenceTo>3227</referenceTo></locality></extent>
        <language>zh</language><script>Hans</script>
      </bibitem>
    XML
  end

  let(:online) do
    <<~XML
      <bibitem id="o1" type="webpage">
        <contributor><role type="author"/><organization><name>中国互联网络信息中心</name></organization></contributor>
        <title format="text/plain" language="zh" script="Hans">第29次中国互联网络发展现状统计报告</title>
        <date type="published"><on>2012-01-16</on></date>
        <date type="accessed"><on>2013-03-04</on></date>
        <uri type="src">http://www.cnnic.net.cn/dtygg/dtgg/201201/t20120116_26411.htm</uri>
        <language>zh</language><script>Hans</script>
      </bibitem>
    XML
  end

  let(:report) do
    <<~XML
      <bibitem id="r1" type="techreport">
        <contributor><role type="author"/><person><name><surname>Maslow</surname><forename>Abraham H</forename></name></person></contributor>
        <contributor><role type="author"/><person><name><surname>Smith</surname><forename>John</forename></name></person></contributor>
        <contributor><role type="author"/><person><name><surname>Doe</surname><forename>Jane</forename></name></person></contributor>
        <contributor><role type="author"/><person><name><surname>Roe</surname><forename>Richard</forename></name></person></contributor>
        <title format="text/plain" language="en" script="Latn">A theory of human motivation</title>
        <date type="published"><on>2019</on></date>
        <contributor><role type="publisher"/><organization><name>World Health Organization</name></organization></contributor>
        <place><city>Geneva</city></place>
        <language>en</language><script>Latn</script>
      </bibitem>
    XML
  end

  it "renders a standard by its title with the [S] type marker" do
    expect(render("zh", standard))
      .to eq("GB/T 20000.1—2014 标准化工作指南 第1部分：标准化和相关活动的通用术语[S]. " \
             "北京: 中国标准出版社, 2014.")
  end

  # The style paths are read from a Ractor worker during conversion: a
  # constant holding unfrozen strings is not shareable and raises
  # Ractor::IsolationError when the worker reads it.
  it "keeps the STYLES table shareable across Ractors" do
    expect(Ractor.shareable?(described_class::STYLES)).to be(true)
  end

  it "renders a monograph with its edition, production and page" do
    expect(render("zh", monograph))
      .to eq("陈登原. 国史旧闻[M]. 2版. 北京: 中华书局, 2000: 29.")
  end

  it "renders a journal article with 等 and 卷(期): 页码" do
    expect(render("zh", article))
      .to eq("袁训来, 陈哲, 肖书海, 等. 蓝田生物群: 一个认识多细胞生物起源和早期演化的新窗口[J]. " \
             "科学通报, 2012, 57(34): 3219-3227.")
  end

  it "renders an online resource with its access date after the date" do
    expect(render("zh", online)).to eq(
      "中国互联网络信息中心. 第29次中国互联网络发展现状统计报告[EB/OL]. (2012)[2013-03-04]. " \
      "<span class='biburl'><fmt-link target='http://www.cnnic.net.cn/dtygg/dtgg/201201/t20120116_26411.htm'>" \
      "http://www.cnnic.net.cn/dtygg/dtgg/201201/t20120116_26411.htm</fmt-link></span>.",
    )
  end

  it "renders names in the GB/T 7714 form in English documents" do
    expect(render("en", report))
      .to eq("MASLOW A, SMITH J, DOE J, et al. A theory of human motivation[R]. " \
             "Geneva: World Health Organization, 2019.")
    expect(render("en", monograph))
      .to eq("陈登原. 国史旧闻[M]. 2nd ed. 北京: 中华书局, 2000: 29.")
  end

  it "feeds the GB reference entries of the presentation phase" do
    expect(convert_references(standard, monograph, article)).to eq(
      ["GB/T\u00A020000.1—2014 标准化工作指南 第1部分：标准化和相关活动的通用术语[S]. 北京: 中国标准出版社, 2014.",
       "陈登原. 国史旧闻[M]. 2版. 北京: 中华书局, 2000: 29.",
       "袁训来, 陈哲, 肖书海, 等. 蓝田生物群: 一个认识多细胞生物起源和早期演化的新窗口[J]. " \
       "科学通报, 2012, 57(34): 3219-3227."],
    )
  end
end
