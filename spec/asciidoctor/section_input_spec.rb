require "spec_helper"
require "json"

RSpec.describe Metanorma::Gb do
  context "with a drafting explanation" do
    subject(:doc) do
      xml = Asciidoctor.convert(input, backend: :gb, header_footer: true)
      Nokogiri::XML(xml).remove_namespaces!
    end

    let(:header) do
      <<~INPUT
        = 编制说明
        Author
        :docfile: test.adoc
        :nodoc:
        :no-isobib:
        :doctype: drafting-explanation
        :language: zh
        :script: Hans
      INPUT
    end

    let(:errors) do
      JSON.parse(File.read("test.diagnostics.json"))
        .fetch("diagnostics").map { |d| d["message"] }.join("\n")
    end

    let(:section_warnings) do
      Regexp.union("section sequencing", "Scope clause missing",
                   "Normative references missing",
                   "Terms & definitions missing",
                   "Document must contain clause after Terms")
    end

    around do |example|
      FileUtils.rm_f "test.diagnostics.json"
      example.run
    ensure
      FileUtils.rm_f "test.diagnostics.json"
    end

    context "with explanation clauses" do
      let(:input) do
        <<~INPUT
          #{header}

          == 工作简况

          本文件说明起草工作。

          == 其他

          无其他事项。
        INPUT
      end

      it "keeps the explanation headings in order" do
        expect(doc.xpath("//sections/clause/title").map(&:text))
          .to eq(%w(工作简况 其他))
      end

      it "does not inject standard sections" do
        expect(doc.xpath("//clause[@type = 'scope'] | //references | //terms"))
          .to be_empty
      end

      it "does not emit ISO section warnings" do
        doc
        expect(errors).not_to match(section_warnings)
      end
    end

    context "with reordered and custom headings" do
      let(:input) do
        <<~INPUT
          #{header}

          == 其他

          无其他事项。

          == 调研记录

          本节记录调研过程。

          == 工作简况

          本文件说明起草工作。
        INPUT
      end

      it "preserves the authored clause sequence" do
        expect(doc.xpath("//sections/clause/title").map(&:text))
          .to eq(%w(其他 调研记录 工作简况))
      end

      it "emits no section warnings for that sequence" do
        doc
        expect(errors).not_to match(section_warnings)
      end
    end

    ["", "作者提供的说明。"].each do |text|
      context "with #{text.empty? ? 'empty' : 'authored'} standard sections" do
        let(:input) do
          <<~INPUT
            #{header}

            == 规范性引用文件

            #{text}

            == 术语和定义

            #{text}
          INPUT
        end

        let(:paragraphs) do
          doc.xpath("//references[@normative = 'true'] | //terms")
            .to_h { |section| [section.name, section.xpath("./p").map(&:text)] }
        end

        it "preserves reference and terms content without boilerplate" do
          expected = text.empty? ? [] : [text]
          expect(paragraphs)
            .to eq("references" => expected, "terms" => expected)
        end
      end
    end
  end

  it "processes sections" do
    output = Asciidoctor.convert(<<~INPUT, backend: :gb, header_footer: true)

      #{ASCIIDOC_BLANK_HDR}

      .Foreword

      Text

      == 引言

      === Introduction Subsection

      == 致谢

      == 范围

      Text

      == 规范性引用文件

      == 术语和定义

      === Term1

      == 术语、定义、符号、代号和缩略语

      === Normal Terms

      ==== Term2

      === 符号、代号和缩略语

      == 符号、代号和缩略语

      == Clause 4

      === Introduction

      === Clause 4.2

      [appendix]
      == Annex

      === Annex A.1

      [%appendix]
      === Appendix 1

      == 参考文献

      === Bibliography Subsection
    INPUT
    expect(strip_guid(output)).to be_xml_equivalent_to <<~OUTPUT
      <?xml version="1.0" encoding="UTF-8"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
      <bibdata type="standard">



      <contributor><role type="author"/><person>
      <name><surname>Author</surname></name>
      </person></contributor><contributor><role type="publisher"/><organization>
      <name>GB</name>
      </organization></contributor><contributor><role type="issuer"/><organization>
      <name>General Administration of Quality Supervision, Inspection and Quarantine; Standardization Administration of China</name>
      </organization></contributor><language>en</language><script>Latn</script><status><stage>published</stage></status><copyright><from>2026</from><owner><organization>
      <name>General Administration of Quality Supervision, Inspection and Quarantine; Standardization Administration of China</name>
      </organization></owner></copyright><ext><doctype>standard</doctype><structuredidentifier><project-number/></structuredidentifier><stagename>International standard</stagename><gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>mandatory</gbmandate><gbtopic>basic</gbtopic></gbtype></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
      <presentation-metadata><document-scheme>2024</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
      <boilerplate>
      #{'  '}
      </boilerplate><preface><foreword id="_" obligation="informative">
      <title id="_">Foreword</title>
      <p id="_">Text</p>
      <p id="_">Main drafters of this document: Author.</p>
      </foreword><introduction id="_" obligation="informative">
      <title id="_">Introduction</title>
      <clause id="_" inline-header="false" obligation="informative">
      <title id="_">Introduction Subsection</title>
      </clause>
      </introduction><acknowledgements id="_" obligation="informative">
      <title id="_">Acknowledgements</title>
      </acknowledgements></preface><sections>


      <clause id="_" type="scope" inline-header="false" obligation="normative">
      <title id="_">Scope</title>
      <p id="_">Text</p>
      </clause>



      <terms id="_" obligation="normative">
      <title id="_">Terms and definitions</title><p id="_">For the purposes of this document, the following terms and definitions apply.</p>
      <term id="_" anchor="term-Term1"><preferred language="zh"><expression><name>1</name></expression></preferred> <preferred language="en"><expression><name>Term1</name></expression></preferred>
       </term>
      </terms>

      <clause id="_" obligation="normative" type="terms">
      <title id="_">Terms, definitions, symbols and abbreviated terms</title>
      <terms id="_" obligation="normative">
      <title id="_">Normal Terms</title><p id="_">For the purposes of this document, the following terms and definitions apply.</p>
      <term id="_" anchor="term-Term2"><preferred language="zh"><expression><name>2</name></expression></preferred> <preferred language="en"><expression><name>Term2</name></expression></preferred>
       </term>
      </terms>

      <definitions id="_" obligation="normative">
      <title id="_">符号、代号和缩略语</title>
      </definitions></clause>

      <definitions id="_" obligation="normative">
      <title id="_">符号、代号和缩略语</title>
      </definitions>
      <clause id="_" inline-header="false" obligation="normative">
      <title id="_">Clause 4</title>
      <clause id="_" inline-header="false" obligation="normative">
      <title id="_">Introduction</title>
      </clause>

      <clause id="_" inline-header="false" obligation="normative">
      <title id="_">Clause 4.2</title>
      </clause>
      </clause>




      </sections><annex id="_" inline-header="false" obligation="normative">
      <title id="_">Annex</title>
      <clause id="_" inline-header="false" obligation="normative">
      <title id="_">Annex A.1</title>
      </clause>

      <clause id="_" inline-header="false" obligation="normative">
      <title id="_">Appendix 1</title>
      </clause>
      </annex><bibliography><references id="_" normative="true" obligation="informative">
      <title id="_">Normative references</title><p id="_">There are no normative references in this document.</p>
      </references><clause id="_" obligation="informative">
      <title id="_">Bibliography</title>
      <references id="_" normative="false" obligation="informative">
      <title id="_">Bibliography Subsection</title>
      </references>
      </clause></bibliography>
      </metanorma>
    OUTPUT
  end

  it "processes sections in Simplified Chinese" do
    output = Asciidoctor.convert(<<~INPUT, backend: :gb, header_footer: true)

      #{ASCIIDOC_BLANK_HDR_ZH}

      .Foreword

      Text

      == 引言

      === Introduction Subsection

      == 致谢

      == 范围

      Text

      == 规范性引用文件

      == 术语和定义

      === Term1

      == 术语、定义、符号、代号和缩略语

      === Normal Terms

      ==== Term2

      === 符号、代号和缩略语

      == 符号、代号和缩略语

      == Clause 4

      === Introduction

      === Clause 4.2

      [appendix]
      == Annex

      === Annex A.1

      [%appendix]
      === Appendix 1

      == 参考文献

      === Bibliography Subsection
    INPUT
    expect(strip_guid(output)).to be_xml_equivalent_to <<~OUTPUT
      <?xml version="1.0" encoding="UTF-8"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
      <bibdata type="standard">



      <contributor><role type="author"/><person>
      <name><surname>Author</surname></name>
      </person></contributor><contributor><role type="publisher"/><organization>
      <name>GB</name>
      </organization></contributor><contributor><role type="issuer"/><organization>
      <name>中华人民共和国国家质量监督检验检疫总局 中国国家标准化管理委员会</name>
      </organization></contributor><language>zh</language><script>Hans</script><status><stage>published</stage></status><copyright><from>2026</from><owner><organization>
      <name>中华人民共和国国家质量监督检验检疫总局 中国国家标准化管理委员会</name>
      </organization></owner></copyright><ext><doctype>standard</doctype><structuredidentifier><project-number/></structuredidentifier><stagename>国家标准</stagename><gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>mandatory</gbmandate><gbtopic>basic</gbtopic></gbtype></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
      <presentation-metadata><document-scheme>2024</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
      <boilerplate>
      #{'  '}
      </boilerplate><preface><foreword id="_" obligation="informative">
      <title id="_">前言</title>
      <p id="_">Text</p>
      <p id="_">本文件主要起草人：Author。</p>
      </foreword><introduction id="_" obligation="informative">
      <title id="_">引言</title>
      <clause id="_" inline-header="false" obligation="informative">
      <title id="_">Introduction Subsection</title>
      </clause>
      </introduction><acknowledgements id="_" obligation="informative">
      <title id="_">致謝</title>
      </acknowledgements></preface><sections>


      <clause id="_" type="scope" inline-header="false" obligation="normative">
      <title id="_">范围</title>
      <p id="_">Text</p>
      </clause>



      <terms id="_" obligation="normative">
      <title id="_">术语和定义</title><p id="_">下列术语和定义适用于本文件。</p>
      <term id="_" anchor="term-Term1"><preferred language="zh"><expression><name>1</name></expression></preferred> <preferred language="en"><expression><name>Term1</name></expression></preferred>
       </term>
      </terms>

      <clause id="_" obligation="normative" type="terms">
      <title id="_">术语、定义、符号、代号和缩略语</title>
      <terms id="_" obligation="normative">
      <title id="_">Normal Terms</title><p id="_">下列术语和定义适用于本文件。</p>
      <term id="_" anchor="term-Term2"><preferred language="zh"><expression><name>2</name></expression></preferred> <preferred language="en"><expression><name>Term2</name></expression></preferred>
       </term>
      </terms>

      <definitions id="_" obligation="normative">
      <title id="_">符号、代号和缩略语</title>
      </definitions></clause>

      <definitions id="_" obligation="normative">
      <title id="_">符号、代号和缩略语</title>
      </definitions>
      <clause id="_" inline-header="false" obligation="normative">
      <title id="_">Clause 4</title>
      <clause id="_" inline-header="false" obligation="normative">
      <title id="_">Introduction</title>
      </clause>

      <clause id="_" inline-header="false" obligation="normative">
      <title id="_">Clause 4.2</title>
      </clause>
      </clause>




      </sections><annex id="_" inline-header="false" obligation="normative">
      <title id="_">Annex</title>
      <clause id="_" inline-header="false" obligation="normative">
      <title id="_">Annex A.1</title>
      </clause>

      <clause id="_" inline-header="false" obligation="normative">
      <title id="_">Appendix 1</title>
      </clause>
      </annex><bibliography><references id="_" normative="true" obligation="informative">
      <title id="_">规范性引用文件</title><p id="_">本文件并没有规范性引用文件。</p>
      </references><clause id="_" obligation="informative">
      <title id="_">参考文献</title>
      <references id="_" normative="false" obligation="informative">
      <title id="_">Bibliography Subsection</title>
      </references>
      </clause></bibliography>
      </metanorma>
    OUTPUT
  end

  it "processes empty terms & definitions" do
    output = Asciidoctor.convert(<<~INPUT, backend: :gb, header_footer: true)

      #{ASCIIDOC_BLANK_HDR}

      == Terms and Definitions
    INPUT
    expect(strip_guid(output)).to be_xml_equivalent_to <<~OUTPUT
      <?xml version="1.0" encoding="UTF-8"?>
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
      <bibdata type="standard">



      <contributor><role type="author"/><person>
      <name><surname>Author</surname></name>
      </person></contributor><contributor><role type="publisher"/><organization>
      <name>GB</name>
      </organization></contributor><contributor><role type="issuer"/><organization>
      <name>General Administration of Quality Supervision, Inspection and Quarantine; Standardization Administration of China</name>
      </organization></contributor><language>en</language><script>Latn</script><status><stage>published</stage></status><copyright><from>2026</from><owner><organization>
      <name>General Administration of Quality Supervision, Inspection and Quarantine; Standardization Administration of China</name>
      </organization></owner></copyright><ext><doctype>standard</doctype><structuredidentifier><project-number/></structuredidentifier><stagename>International standard</stagename><gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>mandatory</gbmandate><gbtopic>basic</gbtopic></gbtype></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
      <presentation-metadata><document-scheme>2024</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
      <boilerplate>
      #{'  '}
      </boilerplate><preface><foreword><title>Foreword</title><p id="_">Main drafters of this document: Author.</p></foreword></preface><sections><terms id="_" obligation="normative">
      <title id="_">Terms and definitions</title><p id="_">No terms and definitions are listed in this document.</p>
      </terms>
      </sections>
      </metanorma>
    OUTPUT
  end
end
