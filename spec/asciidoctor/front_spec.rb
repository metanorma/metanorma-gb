require "spec_helper"


RSpec.describe Metanorma::Gb do
  describe "document types" do
    [
      [nil, nil, "standard"],
      ["mandatory", nil, "standard"],
      ["recommended", nil, "recommendation"],
      ["recommended", "standard", "recommendation"],
      [nil, "drafting-explanation", "drafting-explanation"],
      ["mandatory", "drafting-explanation", "drafting-explanation"],
      ["recommended", "drafting-explanation", "drafting-explanation"],
    ].each do |mandate, doctype, expected|
      context "with mandate #{mandate.inspect}, doctype #{doctype.inspect}" do
        let(:input) do
          attributes = []
          attributes << ":mandate: #{mandate}" if mandate
          attributes << ":doctype: #{doctype}" if doctype
          ASCIIDOC_BLANK_HDR.sub(":nodoc:", "#{attributes.join("\n")}\n:nodoc:")
        end
        let(:xml) do
          Nokogiri::XML(Asciidoctor.convert(input, backend: :gb,
                                                   header_footer: true))
            .remove_namespaces!
        end

        it "uses #{expected}" do
          expect(xml.at("//bibdata/ext/doctype").text).to eq(expected)
        end
      end
    end

    { "mandatory" => "GB", "recommended" => "GB/T" }.each do |mandate, prefix|
      context "with a #{mandate} draft and its drafting explanation" do
        let(:input) do
          <<~INPUT
            = Document title
            Author
            :docfile: test.adoc
            :nodoc:
            :novalid:
            :mandate: #{mandate}
            :docnumber: 123
            :partnumber: 2
            :docstage: 30
            :copyright-year: 2026

          INPUT
        end
        let(:identifiers) do
          explanation = input.sub(":nodoc:",
                                  ":nodoc:\n:doctype: drafting-explanation")
          [input, explanation].map do |source|
            xml = Nokogiri::XML(
              Asciidoctor.convert(source, backend: :gb, header_footer: true),
            )
            xml.remove_namespaces!
            xml.at("//bibdata/docidentifier[@type = 'gb']").text
          end
        end

        it "uses the same #{prefix} identifier for both" do
          expect(identifiers).to eq(["#{prefix} 123.2", "#{prefix} 123.2"])
        end
      end
    end
  end

  describe "absent optional contributor organisations" do
    let(:input) do
      <<~INPUT
        = Document title
        :docfile: test.adoc
        :prefix: T/AAA
        :nodoc:
        :novalid:

      INPUT
    end
    let(:bibdata) do
      output = Asciidoctor.convert(input, backend: :gb, header_footer: true)
      Nokogiri::XML(output).remove_namespaces!.at("//bibdata")
    end

    %w[authority proposer].each do |role|
      it "omits the #{role}" do
        expect(bibdata.xpath("contributor[role/@type = '#{role}']")).to be_empty
      end
    end

    it "omits author organisations" do
      expect(bibdata.xpath("contributor[role/@type = 'author']/organization"))
        .to be_empty
    end

    %w[publisher issuer].each do |role|
      it "keeps the GB default for #{role}" do
        name = bibdata.at_xpath(
          "contributor[role/@type = '#{role}']/organization/name",
        )
        expect(name.text).to eq("GB")
      end
    end
  end

  it "processes metadata" do
    expect(Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)).to be_xml_equivalent_to <<~"OUTPUT"

      = Document title
      Author
      :docfile: test.adoc
      :mandate: mandatory
      :author: Fred Bloggs, Joe Schmoe
      :copyright-year: 1999
      :technical-committee-type: Governance
      :technical-committee: Technical
      :iso-standard: ISO 1012
      :obsoletes: GB/T 134, Source Frequency Regulation
      :obsoletes-parts: Section 3-5
      :scope: national
      :topic: Radio
      :published-date: 2018-01-01
      :library-ccs: 12, 34
      :library-plan: AB
      :author-committee: AC
      :author-committee_2: BC
      :publisher: P
      :authority: Q
      :proposer: X
      :issuer: Y
      :title-intro-en: Title 1
      :title-main-en: Title 2
      :title-part-en: Title 3
      :title-intro-zh: Title 4
      :title-main-zh: Title 5
      :title-part-zh: Title 6
      :docnumber: 123
      :nodoc:
      :novalid:

    INPUT
<?xml version="1.0" encoding="UTF-8"?>
<metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
<bibdata type="standard">
<title language="en" format="plain" type="main">Title 1 — Title 2 — Title 3</title>

<title language="en" format="plain" type="title-intro">Title 1</title>

<title language="en" format="plain" type="title-main">Title 2</title>

<title language="en" format="plain" type="title-part">Title 3</title>

<title language="zh" format="plain" type="main">Title 4 — Title 5 — Title 6</title>

<title language="zh" format="plain" type="title-intro">Title 4</title>

<title language="zh" format="plain" type="title-main">Title 5</title>

<title language="zh" format="plain" type="title-part">Title 6</title>
<docidentifier type="gb">GB 123—1999</docidentifier><docnumber>123</docnumber><date type="published"><on>2018-01-01</on></date><contributor><role type="author"/><person>
<name><surname>Fred Bloggs</surname></name>
</person></contributor><contributor><role type="technical-committee"/><organization><name>Technical</name></organization></contributor><contributor><role type="author"/><person>
<name><surname>Joe Schmoe</surname></name>
</person></contributor><contributor><role type="author"/><organization>
<name>AC</name>
</organization></contributor><contributor><role type="author"/><organization>
<name>BC</name>
</organization></contributor><contributor><role type="publisher"/><organization>
<name>P</name>
</organization></contributor><contributor><role type="authority"/><organization>
<name>Q</name>
</organization></contributor><contributor><role type="proposer"/><organization>
<name>X</name>
</organization></contributor><contributor><role type="issuer"/><organization>
<name>Y</name>
</organization></contributor><language>zh</language><script>Hans</script><status><stage>published</stage></status><copyright><from>1999</from><owner><organization>
<name>Y</name>
</organization></owner></copyright><relation type="adoptedFrom"><description>equivalent</description><bibitem>
<title>[not supplied]</title>
<docidentifier>ISO 1012</docidentifier></bibitem>
</relation><relation type="obsoletes"><bibitem>
<title> Source Frequency Regulation</title>
<docidentifier>GB/T 134</docidentifier></bibitem>
<localityStack><locality type="section"><referenceFrom>3</referenceFrom><referenceTo>5</referenceTo></locality></localityStack></relation><ext><doctype>standard</doctype><gbcommittee type="Governance">Technical</gbcommittee><structuredidentifier><project-number>GB 123</project-number></structuredidentifier><stagename>国家标准</stagename><gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>mandatory</gbmandate><gbtopic>Radio</gbtopic></gbtype><ccs>12</ccs><ccs>34</ccs><plannumber>AB</plannumber></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
<presentation-metadata><document-scheme>1989</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
<boilerplate>
  
</boilerplate><preface><foreword><title>前言</title><p id="_75514bcd-0f3a-dc01-6a7f-6068951ed8fd">本文件由X提出。</p><p id="_02fd14c4-8486-2d62-d901-f15c46599966">本文件由Q归口。</p><p id="_e7e76021-2132-7ca8-431f-dae24ae474b7">本文件起草单位：AC、BC。</p><p id="_035ee969-985d-c93e-3b9d-c3429c280c01">本文件主要起草人：Fred Bloggs、Joe Schmoe。</p></foreword></preface><sections> </sections>
</metanorma>
    OUTPUT
  end

  it "processes metadata" do
    expect(Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)).to be_xml_equivalent_to <<~"OUTPUT"

      = Document title
      Author
      :docfile: test.adoc
      :mandate: recommendation
      :iso-standard: ISO 1012, Televisual Frequencies
      :equivalence: nonequivalent
      :prefix: T/AAA
      :docnumber: 123
      :language: en
      :script: Latn
      :nodoc:
      :novalid:

    INPUT
<?xml version="1.0" encoding="UTF-8"?>
<metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
<bibdata type="standard">



<docidentifier type="gb">T/AAA 123</docidentifier><docnumber>123</docnumber><contributor><role type="author"/><person>
<name><surname>Author</surname></name>
</person></contributor><contributor><role type="publisher"/><organization>
<name>GB</name>
</organization></contributor><contributor><role type="issuer"/><organization>
<name>GB</name>
</organization></contributor><language>en</language><script>Latn</script><status><stage>published</stage></status><copyright><from>#{Date.today.year}</from><owner><organization>
<name>GB</name>
</organization></owner></copyright><relation type="adoptedFrom"><description>nonequivalent</description><bibitem>
<title> Televisual Frequencies</title>
<docidentifier>ISO 1012</docidentifier></bibitem>
</relation><ext><doctype>recommendation</doctype><structuredidentifier><project-number>T/AAA 123</project-number></structuredidentifier><stagename>International standard</stagename><gbtype><gbscope>group</gbscope><gbprefix>AAA</gbprefix><gbmandate>recommendation</gbmandate><gbtopic>basic</gbtopic></gbtype></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
<presentation-metadata><document-scheme>2024</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
<boilerplate>
  
</boilerplate><preface><foreword><title>Foreword</title><p id="_d2c93ff8-9a46-7153-459e-69d1b27b82d4">Main drafters of this document: Author.</p></foreword></preface><sections> </sections>
</metanorma>
    OUTPUT
  end

  it "processes metadata" do
    expect(Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)).to be_xml_equivalent_to <<~"OUTPUT"

      = Document title
      Author
      :docfile: test.adoc
      :prefix: Q/Z/BBB
      :docnumber: 123
      :nodoc:
      :novalid:

    INPUT
<?xml version="1.0" encoding="UTF-8"?>
<metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
<bibdata type="standard">



<docidentifier type="gb">Q/BBB 123</docidentifier><docnumber>123</docnumber><contributor><role type="author"/><person>
<name><surname>Author</surname></name>
</person></contributor><contributor><role type="publisher"/><organization>
<name>GB</name>
</organization></contributor><contributor><role type="issuer"/><organization>
<name>GB</name>
</organization></contributor><language>zh</language><script>Hans</script><status><stage>published</stage></status><copyright><from>#{Date.today.year}</from><owner><organization>
<name>GB</name>
</organization></owner></copyright><ext><doctype>standard</doctype><structuredidentifier><project-number>Q/BBB 123</project-number></structuredidentifier><stagename>国家标准</stagename><gbtype><gbscope>enterprise</gbscope><gbprefix>BBB</gbprefix><gbmandate>mandatory</gbmandate><gbtopic>basic</gbtopic></gbtype></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
<presentation-metadata><document-scheme>2024</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
<boilerplate>
  
</boilerplate><preface><foreword><title>前言</title><p id="_77f3d8a0-4bdc-9053-7ab8-ad01d7aa2400">本文件主要起草人：Author。</p></foreword></preface><sections> </sections>
</metanorma>
    OUTPUT
  end

  it "processes metadata" do
    expect(Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)).to be_xml_equivalent_to <<~"OUTPUT"

      = Document title
      Author
      :docfile: test.adoc
      :mandate: guide
      :docnumber: 123
      :nodoc:
      :novalid:
      :language: en
      :script: Latn

    INPUT
<?xml version="1.0" encoding="UTF-8"?>
<metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
<bibdata type="standard">



<docidentifier type="gb">GB/Z 123</docidentifier><docnumber>123</docnumber><contributor><role type="author"/><person>
<name><surname>Author</surname></name>
</person></contributor><contributor><role type="publisher"/><organization>
<name>GB</name>
</organization></contributor><contributor><role type="issuer"/><organization>
<name>General Administration of Quality Supervision, Inspection and Quarantine; Standardization Administration of China</name>
</organization></contributor><language>en</language><script>Latn</script><status><stage>published</stage></status><copyright><from>#{Date.today.year}</from><owner><organization>
<name>General Administration of Quality Supervision, Inspection and Quarantine; Standardization Administration of China</name>
</organization></owner></copyright><ext><doctype>guide</doctype><structuredidentifier><project-number>GB/Z 123</project-number></structuredidentifier><stagename>International standard</stagename><gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>guide</gbmandate><gbtopic>basic</gbtopic></gbtype></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
<presentation-metadata><document-scheme>2024</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
<boilerplate>
  
</boilerplate><preface><foreword><title>Foreword</title><p id="_d2c93ff8-9a46-7153-459e-69d1b27b82d4">Main drafters of this document: Author.</p></foreword></preface><sections> </sections>
</metanorma>
    OUTPUT
  end

  it "processes metadata" do
    expect(Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)).to be_xml_equivalent_to <<~"OUTPUT"

      = Document title
      Author
      :docfile: test.adoc
      :scope: local
      :prefix: DB81/T
      :docnumber: 123
      :nodoc:
      :novalid:
      :language: en
      :script: Latn

    INPUT
<?xml version="1.0" encoding="UTF-8"?>
<metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
<bibdata type="standard">



<docidentifier type="gb">DB81/123</docidentifier><docnumber>123</docnumber><contributor><role type="author"/><person>
<name><surname>Author</surname></name>
</person></contributor><contributor><role type="publisher"/><organization>
<name>GB</name>
</organization></contributor><contributor><role type="issuer"/><organization>
<name>Hong Kong Special Administrative Region</name>
</organization></contributor><language>en</language><script>Latn</script><status><stage>published</stage></status><copyright><from>#{Date.today.year}</from><owner><organization>
<name>Hong Kong Special Administrative Region</name>
</organization></owner></copyright><ext><doctype>standard</doctype><structuredidentifier><project-number>DB81/123</project-number></structuredidentifier><stagename>International standard</stagename><gbtype><gbscope>local</gbscope><gbprefix>81</gbprefix><gbmandate>mandatory</gbmandate><gbtopic>basic</gbtopic></gbtype></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
<presentation-metadata><document-scheme>2024</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
<boilerplate>
  
</boilerplate><preface><foreword><title>Foreword</title><p id="_d2c93ff8-9a46-7153-459e-69d1b27b82d4">Main drafters of this document: Author.</p></foreword></preface><sections> </sections>
</metanorma>
    OUTPUT
  end

  it "processes metadata" do
    expect(Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)).to be_xml_equivalent_to <<~"OUTPUT"

      = Document title
      Author
      :docfile: test.adoc
      :scope: local
      :prefix: GB/Z
      :docnumber: 123
      :nodoc:
      :novalid:

    INPUT
<?xml version="1.0" encoding="UTF-8"?>
<metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
<bibdata type="standard">



<docidentifier type="gb">DBGB/123</docidentifier><docnumber>123</docnumber><contributor><role type="author"/><person>
<name><surname>Author</surname></name>
</person></contributor><contributor><role type="publisher"/><organization>
<name>GB</name>
</organization></contributor><contributor><role type="issuer"/><organization>
<name>GB</name>
</organization></contributor><language>zh</language><script>Hans</script><status><stage>published</stage></status><copyright><from>#{Date.today.year}</from><owner><organization>
<name>GB</name>
</organization></owner></copyright><ext><doctype>standard</doctype><structuredidentifier><project-number>DBGB/123</project-number></structuredidentifier><stagename>国家标准</stagename><gbtype><gbscope>local</gbscope><gbprefix>GB</gbprefix><gbmandate>mandatory</gbmandate><gbtopic>basic</gbtopic></gbtype></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
<presentation-metadata><document-scheme>2024</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
<boilerplate>
  
</boilerplate><preface><foreword><title>前言</title><p id="_77f3d8a0-4bdc-9053-7ab8-ad01d7aa2400">本文件主要起草人：Author。</p></foreword></preface><sections> </sections>
</metanorma>
    OUTPUT
  end

  it "processes metadata" do
    expect(strip_guid(Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true))).to be_xml_equivalent_to <<~"OUTPUT"

      = Document title
      Author
      :docfile: test.adoc
      :scope: local
      :prefix: GB
      :docnumber: 123
      :nodoc:
      :novalid:
      :status: 30
      :language: en

    INPUT
<?xml version="1.0" encoding="UTF-8"?>
<metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
<bibdata type="standard">



<docidentifier type="gb">DBGB/123</docidentifier><docnumber>123</docnumber><contributor><role type="author"/><person>
<name><surname>Author</surname></name>
</person></contributor><contributor><role type="publisher"/><organization>
<name>GB</name>
</organization></contributor><contributor><role type="issuer"/><organization>
<name>GB</name>
</organization></contributor><language>en</language><script>Latn</script><status><stage>30</stage></status><copyright><from>#{Date.today.year}</from><owner><organization>
<name>GB</name>
</organization></owner></copyright><ext><doctype>standard</doctype><structuredidentifier><project-number>DBGB/123</project-number></structuredidentifier><stagename>Committee draft</stagename><gbtype><gbscope>local</gbscope><gbprefix>GB</gbprefix><gbmandate>mandatory</gbmandate><gbtopic>basic</gbtopic></gbtype></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
<presentation-metadata><document-scheme>2024</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
<boilerplate>
  
  <legal-statement>
    <clause>
      
      <p id="_">在提交反馈意见时，请将您知道的相关专利连同支持性文件一并附上。</p>
      
    </clause>
  </legal-statement>
  
</boilerplate><preface><foreword><title>Foreword</title><p id="_">Main drafters of this document: Author.</p></foreword></preface><sections> </sections>
</metanorma>
    OUTPUT
  end

  it "tags the language variants of organisation attributes by language" do
    out = Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :novalid:
      :proposer: 国家密码管理局
      :proposer-en: State Cryptography Administration
      :technical-committee: 密码行业标准化技术委员会
      :technical-committee-en: Cryptography Standardization Technical Committee
    INPUT
    doc = Moxml.parse(out)
    ns = { "m" => "https://www.metanorma.org/ns/standoc" }
    org = doc.at_xpath(
      "//m:contributor[m:role/@type = 'proposer']/m:organization", ns
    )
    expect(org.at_xpath("m:name[@language = 'zh']", ns).text)
      .to eq "国家密码管理局"
    expect(org.at_xpath("m:name[@language = 'en']", ns).text)
      .to eq "State Cryptography Administration"
    committee = doc.at_xpath(
      "//m:contributor[m:role/@type = 'technical-committee']/m:organization", ns
    )
    expect(committee.at_xpath("m:name[@language = 'en']", ns).text)
      .to eq "Cryptography Standardization Technical Committee"
  end
end
