require "spec_helper"
require "tmpdir"
require "zip"

RSpec.describe Metanorma::Gb do # rubocop:disable RSpec/SpecFilePathFormat
  context "with untitled clauses authored in AsciiDoc" do
    let(:source) do
      ISOBIB_BLANK_HDR.rstrip + "\n" + <<~ADOC
        :toclevels: 6

        [[chapter]]
        == Titled chapter

        Chapter body.

        [[untitled-1]]
        [%untitled]
        === {blank}

        Untitled text 1

        [[untitled-2]]
        [%untitled]
        ==== {blank}

        Untitled text 2

        [[untitled-3]]
        [%untitled]
        ===== {blank}

        Untitled text 3

        [[untitled-4]]
        [%untitled]
        ====== {blank}

        Untitled text 4

        :leveloffset: +1

        [[untitled-5]]
        [%untitled]
        ====== {blank}

        Untitled text 5

        [[titled-deep]]
        ====== Titled deep clause

        Deep body.

        :leveloffset: -1
      ADOC
    end

    let(:presentation_xml) do
      Dir.mktmpdir do |dir|
        Dir.chdir(dir) do
          semantic = Asciidoctor.convert(source, backend: :gb,
                                                 header_footer: true)
          presentation = Metanorma::Gb::Presentation::XMLConvert.new({})
            .convert("untitled", semantic, true)
          Nokogiri::XML(presentation).remove_namespaces!
        end
      end
    end

    # GB clause levels one to five are XML depths two to six.
    let(:presentation_clauses) do
      (1..5).map do |level|
        clause = presentation_xml.at_xpath("//clause[@id='untitled-#{level}']")
        title = clause.at_xpath("./fmt-title")
        [clause["inline-header"], clause.at_xpath("./title"),
         title["depth"], title.text]
      end
    end

    it "keeps only the clause number in each inline fmt-title" do
      expected = (1..5).map do |level|
        ["true", nil, (level + 1).to_s, "1#{'.1' * level}"]
      end
      expect(presentation_clauses).to eq(expected)
    end
  end

  describe Metanorma::Gb::Docx::Adapter do
    let(:untitled_chain) do
      (1..6).reverse_each.reduce("") do |children, depth|
        <<~XML
          <clause id="untitled-#{depth}" untitled="true" inline-header="true">
            <p id="body-#{depth}">Untitled text #{depth}</p>
            #{children}
          </clause>
        XML
      end
    end

    let(:input) do
      <<~XML
        <gb-standard xmlns="http://riboseinc.com/gbstandard">
          <bibdata><language>en</language><script>Latn</script></bibdata>
          <metanorma-extension><presentation-metadata>
            <doc-toc-heading-levels>6</doc-toc-heading-levels>
          </presentation-metadata></metanorma-extension>
          <sections>
            <clause id="titled"><title>Titled chapter</title><p>Body</p></clause>
            #{untitled_chain}
          </sections>
        </gb-standard>
      XML
    end

    let(:presentation) do
      Metanorma::Gb::Presentation::XMLConvert.new({}).convert("untitled", input,
                                                         true)
    end

    let(:docx) do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "untitled.docx")
        described_class.new.convert(presentation, path)
        Zip::File.open(path) { |zip| Nokogiri::XML(zip.read("word/document.xml")) }
      end
    end

    def paragraph(id)
      docx.at_xpath("//w:body/w:p[w:bookmarkStart/@w:name='#{id}']")
    end

    def properties(para)
      %w[pStyle numPr/numId numPr/ilvl].map do |property|
        path = property.split("/").map { |name| "w:#{name}" }.join("/")
        para.at_xpath("w:pPr/#{path}/@w:val")&.value
      end
    end

    def text(para)
      para.xpath(".//w:t").text
    end

    # DOCX gap: a first-level untitled clause (2) is rendered as a body
    # paragraph with the number as leading text; only deeper clauses get the
    # SET 2025 titleless styles a0..a4 with template numbering.
    it "applies the SET 2025 untitled styles by clause depth" do
      styles = (2..6).map { |depth| properties(paragraph("body-#{depth}")) }
      expect(styles).to eq((0..4).map { |i| ["a#{i}", "15", (i + 2).to_s] })
    end

    it "keeps the first-level number leading its text" do
      expect(text(paragraph("body-1"))).to eq("2Untitled text 1")
    end

    it "keeps each deeper untitled clause's text in the numbered paragraph" do
      texts = (2..6).map { |depth| text(paragraph("body-#{depth}")) }
      expect(texts).to eq((2..6).map { |i| "Untitled text #{i}" })
    end

    it "puts the clause number in the presentation fmt-title" do
      xml = Nokogiri::XML(presentation).remove_namespaces!
      numbers = (1..6).map do |depth|
        xml.at_xpath("//clause[@id='untitled-#{depth}']/fmt-title").text
      end
      expect(numbers).to eq((0..5).map { |i| "2#{'.1' * i}" })
    end

    it "includes only the titled chapter in the TOC" do
      anchors = docx.xpath("//w:hyperlink/@w:anchor").map(&:value)
      expect(anchors.size).to eq(1)
    end

    context "with an untitled clause in an annex" do
      let(:input) do
        super().sub("</gb-standard>", <<~XML)
          <annex id="a1" obligation="normative">
            <title>Annex</title>
            <clause id="ac1" untitled="true"><p>Annex text</p></clause>
          </annex>
          </gb-standard>
        XML
      end

      # DOCX gap: the adapter renders the annex clause as a body paragraph
      # with the number as leading text, not with the annex titleless styles.
      it "numbers the annex clause A.1 in the presentation XML" do
        xml = Nokogiri::XML(presentation).remove_namespaces!
        expect(xml.at_xpath("//annex/clause/fmt-title").text).to eq("A.1")
      end

      it "keeps the annex paragraph text free of the number in DOCX" do
        pending "DOCX adapter puts A.1 inline in the annex paragraph; " \
                "annex titleless styles are not wired (ClauseRenderer card)"
        expect(text(paragraph("ac1"))).to eq("Annex text")
      end
    end

    context "when untitled clauses start with blocks" do
      let(:input) do
        super().sub("</clause>", <<~XML)
          <clause id="table-first" untitled="true">
            <table id="t1">
              <name>Tab</name><tbody><tr><td>x</td></tr></tbody>
            </table>
          </clause>
          <clause id="code-first" untitled="true">
            <sourcecode id="s1">puts 1</sourcecode><p>After</p>
          </clause>
          </clause>
        XML
      end

      it "keeps the number separate from a table caption" do
        number = paragraph("table-first")
        caption = paragraph("t1")
        expect([text(caption), number.next_element == caption, text(number),
                properties(number)])
          .to eq(["Table 1\u00A0— Tab", true, "", %w[a0 15 2]])
      end

      it "keeps the number separate from a source code paragraph" do
        number = paragraph("code-first")
        code = paragraph("s1")
        expect([number.next_element, text(number), properties(number)])
          .to eq([code, "", %w[a0 15 2]])
      end
    end
  end

  describe Metanorma::Gb::Presentation::XMLConvert do
    let(:options) { {} }

    let(:presentation) do
      xml = described_class.new(options).convert("test", input, true)
      strip_date(xml.sub(%r{<localized-strings>.*</localized-strings>}m, ""))
    end

    context "with clause names" do
      let(:input) do
        <<~INPUT
              <gb-standard xmlns="http://riboseinc.com/gbstandard">
              <bibdata>
              <language>en</language>
              <script>Latn</script>
              </bibdata>
                     <sections>
                     <clause id="M" inline-header="false" obligation="normative"><title>Clause 4</title><clause id="N" inline-header="false" obligation="normative">
               <title>Introduction</title>
             </clause>
             <clause id="O" inline-header="true" obligation="normative">
               <title>Clause 4.2</title>
             </clause></clause>
              </sections>
          </gb-standard>
        INPUT
      end

      let(:expected) do
        <<~OUTPUT
          <?xml version="1.0"?>
          <gb-standard xmlns="http://riboseinc.com/gbstandard" type="presentation">
              <bibdata>
              <language current="true">en</language>
              <script current="true">Latn</script>
              </bibdata>
                     <preface><clause type="toc" id="_51f71510-ce18-7db8-84af-dbaa1d3c48ac" displayorder="1"><fmt-title depth="1" id="_74dc20cf-09d4-f5b8-b126-8ab19c5e2b77">Contents</fmt-title></clause>
           </preface><sections>
                     <clause id="M" inline-header="false" obligation="normative" semx-id="M" displayorder="2"><title id="_788fd270-32c8-b2a7-158a-3e3b6ff43d0d"><fmt-annotation-start id="_8b0e317c-12c2-1a72-ac03-76bb7289f131" source="M" target="_db78a9f2-3cfb-912d-f582-1c34c666e4a7" end="M" author="" date="2026-10-21"/>Clause 4<fmt-annotation-end id="_5869d64f-13b7-9674-abf7-87957caecd3c" source="M" target="_db78a9f2-3cfb-912d-f582-1c34c666e4a7" start="M" author="" date="2026-10-21"/></title><fmt-title depth="1" id="_5b21e241-66d9-b139-6dbe-b394805b2a1a"><span class="fmt-caption-label"><semx element="autonum" source="M">1</semx></span><span class="fmt-caption-delim"><tab/></span><semx element="title" source="_788fd270-32c8-b2a7-158a-3e3b6ff43d0d">Clause 4</semx></fmt-title><fmt-xref-label><span class="fmt-element-name">Clause</span> <semx element="autonum" source="M">1</semx></fmt-xref-label><clause id="N" inline-header="false" obligation="normative" semx-id="N">
               <title id="_45a8786f-d4a1-36bb-95c9-25a17f463542">Introduction</title><fmt-title depth="2" id="_268ec94d-cec7-6bf4-0d01-39a3b1a035f5"><span class="fmt-caption-label"><semx element="autonum" source="M">1</semx><span class="fmt-autonum-delim">.</span><semx element="autonum" source="N">1</semx></span><span class="fmt-caption-delim"><tab/></span><semx element="title" source="_45a8786f-d4a1-36bb-95c9-25a17f463542">Introduction</semx></fmt-title><fmt-xref-label><semx element="autonum" source="M">1</semx><span class="fmt-autonum-delim">.</span><semx element="autonum" source="N">1</semx></fmt-xref-label>
             </clause>
             <clause id="O" inline-header="true" obligation="normative" semx-id="O">
               <title id="_c445d5f9-21da-e613-2bf7-d25c551e8fbc">Clause 4.2</title><fmt-title depth="2" id="_166deb69-8e68-834d-2b2a-efe68c63d9dd"><span class="fmt-caption-label"><semx element="autonum" source="M">1</semx><span class="fmt-autonum-delim">.</span><semx element="autonum" source="O">2</semx></span><span class="fmt-caption-delim"><tab/></span><semx element="title" source="_c445d5f9-21da-e613-2bf7-d25c551e8fbc">Clause 4.2</semx></fmt-title><fmt-xref-label><semx element="autonum" source="M">1</semx><span class="fmt-autonum-delim">.</span><semx element="autonum" source="O">2</semx></fmt-xref-label>
             </clause></clause>
              </sections>
          <annotation-container><annotation date="2026-10-21" reviewer="Metanorma" id="_34c75662-e908-8bc8-0b78-19d6335967b0" from="M" to="M">
          <p><strong>Metadata warnings:</strong></p> <p>Secretariat is missing.</p><p>Editorial groups are missing.</p><p>Document date is missing.</p>
          </annotation><fmt-annotation-body date="2026-10-21" reviewer="Metanorma" from="_8b0e317c-12c2-1a72-ac03-76bb7289f131" to="_5869d64f-13b7-9674-abf7-87957caecd3c" id="_db78a9f2-3cfb-912d-f582-1c34c666e4a7"><semx element="annotation" source="_34c75662-e908-8bc8-0b78-19d6335967b0">
          <p><strong>Metadata warnings:</strong></p> <p>Secretariat is missing.</p><p>Editorial groups are missing.</p><p>Document date is missing.</p>
          </semx></fmt-annotation-body>
          </annotation-container></gb-standard>
        OUTPUT
      end

      it "processes clause names" do
        expect(presentation).to be_xml_equivalent_to strip_date(expected)
      end
    end

    context "with heading numbers suppressed" do
      let(:options) { { suppressheadingnumbers: true } }

      let(:input) do
        <<~INPUT
              <gb-standard xmlns="http://riboseinc.com/gbstandard">
              <bibdata>
              <language>en</language>
              <script>Latn</script>
              </bibdata>
                     <sections>
                     <clause id="M" inline-header="false" obligation="normative"><title>Clause 4</title><clause id="N" inline-header="false" obligation="normative">
               <title>Introduction</title>
             </clause>
             <clause id="O" inline-header="true" obligation="normative">
               <title>Clause 4.2</title>
             </clause></clause>
              </sections>
          </gb-standard>
        INPUT
      end

      let(:expected) do
        <<~OUTPUT
          <?xml version="1.0"?>
          <gb-standard xmlns="http://riboseinc.com/gbstandard" type="presentation">
              <bibdata>
              <language current="true">en</language>
              <script current="true">Latn</script>
              </bibdata>
                     <preface><clause type="toc" id="_51f71510-ce18-7db8-84af-dbaa1d3c48ac" displayorder="1"><fmt-title depth="1" id="_74dc20cf-09d4-f5b8-b126-8ab19c5e2b77">Contents</fmt-title></clause>
           </preface><sections>
                     <clause id="M" inline-header="false" obligation="normative" semx-id="M" displayorder="2"><title id="_788fd270-32c8-b2a7-158a-3e3b6ff43d0d"><fmt-annotation-start id="_8b0e317c-12c2-1a72-ac03-76bb7289f131" source="M" target="_db78a9f2-3cfb-912d-f582-1c34c666e4a7" end="M" author="" date="2026-10-21"/>Clause 4<fmt-annotation-end id="_5869d64f-13b7-9674-abf7-87957caecd3c" source="M" target="_db78a9f2-3cfb-912d-f582-1c34c666e4a7" start="M" author="" date="2026-10-21"/></title><fmt-title depth="1" id="_d516ca28-9706-b12c-fca2-e7517cd569b0"><semx element="title" source="_788fd270-32c8-b2a7-158a-3e3b6ff43d0d">Clause 4</semx></fmt-title><clause id="N" inline-header="false" obligation="normative" semx-id="N">
               <title id="_6cfac2a1-6dab-3b74-e24f-cb8c73051465">Introduction</title><fmt-title depth="2" id="_a61e2915-df12-ce5b-9809-9a4e8ab284b6"><semx element="title" source="_6cfac2a1-6dab-3b74-e24f-cb8c73051465">Introduction</semx></fmt-title>
             </clause>
             <clause id="O" inline-header="true" obligation="normative" semx-id="O">
               <title id="_a49835e8-c93e-3a2c-3958-b2686a37bc43">Clause 4.2</title><fmt-title depth="2" id="_502d9459-6080-4756-c2d1-5c2eb5c94516"><semx element="title" source="_a49835e8-c93e-3a2c-3958-b2686a37bc43">Clause 4.2</semx></fmt-title>
             </clause></clause>
              </sections>
          <annotation-container><annotation date="2026-10-21" reviewer="Metanorma" id="_34c75662-e908-8bc8-0b78-19d6335967b0" from="M" to="M">
          <p><strong>Metadata warnings:</strong></p> <p>Secretariat is missing.</p><p>Editorial groups are missing.</p><p>Document date is missing.</p>
          </annotation><fmt-annotation-body date="2026-10-21" reviewer="Metanorma" from="_8b0e317c-12c2-1a72-ac03-76bb7289f131" to="_5869d64f-13b7-9674-abf7-87957caecd3c" id="_db78a9f2-3cfb-912d-f582-1c34c666e4a7"><semx element="annotation" source="_34c75662-e908-8bc8-0b78-19d6335967b0">
          <p><strong>Metadata warnings:</strong></p> <p>Secretariat is missing.</p><p>Editorial groups are missing.</p><p>Document date is missing.</p>
          </semx></fmt-annotation-body>
          </annotation-container></gb-standard>
        OUTPUT
      end

      it "processes clause names, suppressing heading numbers" do
        expect(presentation).to be_xml_equivalent_to strip_date(expected)
      end
    end

    context "with annex names" do
      let(:input) do
        <<~INPUT
              <gb-standard xmlns="http://riboseinc.com/gbstandard">
              <bibdata>
              <language>en</language>
              <script>Latn</script>
              </bibdata>
              <annex id="P" inline-header="false" obligation="normative">
               <title>Annex</title>
              </annex>#{' '}
          </gb-standard>
        INPUT
      end

      let(:expected) do
        <<~OUTPUT
          <?xml version="1.0"?>
          <gb-standard xmlns="http://riboseinc.com/gbstandard" type="presentation">
              <bibdata>
              <language current="true">en</language>
              <script current="true">Latn</script>
              </bibdata>
              <preface><clause type="toc" id="_51f71510-ce18-7db8-84af-dbaa1d3c48ac" displayorder="1"><fmt-title depth="1" id="_74dc20cf-09d4-f5b8-b126-8ab19c5e2b77">Contents</fmt-title></clause>
           </preface><annex id="P" inline-header="false" obligation="normative" semx-id="P" autonum="A" displayorder="2">
               <title id="_55f59f2c-1671-fcb7-5ebf-e1ef7fe69ddf">Annex</title><fmt-title id="_5356e58e-87df-b5b0-72a7-8c75a8188868"><strong><span class="fmt-caption-label"><span class="fmt-element-name">Annex</span> <semx element="autonum" source="P">A</semx></span></strong><br/><span class="fmt-obligation">(normative)</span><span class="fmt-caption-delim"><br/><br/></span><semx element="title" source="_55f59f2c-1671-fcb7-5ebf-e1ef7fe69ddf"><strong>Annex</strong></semx></fmt-title><fmt-xref-label><span class="fmt-element-name">Annex</span> <semx element="autonum" source="P">A</semx></fmt-xref-label><variant-title type="toc"><span class="fmt-caption-label"><span class="fmt-element-name">Annex</span> <semx element="autonum" source="P">A</semx></span><span class="fmt-caption-delim"><tab/></span><semx element="title" source="_55f59f2c-1671-fcb7-5ebf-e1ef7fe69ddf">Annex</semx></variant-title>
              </annex>#{' '}
          </gb-standard>
        OUTPUT
      end

      it "processes annex names" do
        expect(presentation).to be_xml_equivalent_to strip_date(expected)
      end
    end
  end
end
