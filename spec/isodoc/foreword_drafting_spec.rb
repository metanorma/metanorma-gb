require "spec_helper"
require "metanorma/html/generator"
require "tmpdir"
require "zip"

foreword_cases = {
  "zh" => ["Hans", "前言",
           ["本文件由甲提出。", "本文件由乙归口。",
            "本文件起草单位：A、B、C。",
            "本文件主要起草人：P、Q、R。"]],
  "en" => ["Latn", "Foreword",
           ["This document was proposed by X.",
            "This document is under the jurisdiction of Y.",
            "Drafting organizations of this document: A, B, C.",
            "Main drafters of this document: P, Q, R."]],
}.freeze

RSpec.describe "Foreword drafting lines" do # rubocop:disable RSpec/DescribeClass
  def semantic(lang, script, title, lines)
    paragraphs = lines.each_with_index.map do |line, i|
      %(<p id="d#{i}">#{line}</p>)
    end.join
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="gb">
        <bibdata type="standard">
          <title type="title-main" language="#{lang}">Title</title>
          <docidentifier type="gb">GB/T 20223</docidentifier>
          <docnumber>20223</docnumber>
          <language>#{lang}</language><script>#{script}</script>
          <status><stage abbreviation="PRF">60</stage></status>
          <ext>
            <doctype>standard</doctype>
            <gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>recommended</gbmandate></gbtype>
          </ext>
        </bibdata>
        <preface><foreword id="fwd"><title>#{title}</title>#{paragraphs}</foreword></preface>
        <sections><clause id="scope" type="scope"><title>Scope</title><p id="s">Text.</p></clause></sections>
      </metanorma>
    XML
  end

  foreword_cases.each do |lang, (script, title, lines)|
    context "with #{lang} lines" do
      let(:presentation) do
        IsoDoc::Gb::PresentationXMLConvert.new({})
          .convert("test", semantic(lang, script, title, lines), true)
      end
      let(:word_texts) do
        Dir.mktmpdir("gb-foreword-drafting") do |dir|
          filename = File.join(dir, "test.docx")
          IsoDoc::Gb::Docx::Adapter.new.convert(presentation, filename)
          doc = Zip::File.open(filename) do |zip|
            Nokogiri::XML(zip.read("word/document.xml"))
          end
          heading = doc.at_xpath("//w:p[w:bookmarkStart[@w:name='fwd']]")
          heading.xpath("following-sibling::w:p").take_while do |paragraph|
            !paragraph.at_xpath("w:pPr/w:sectPr")
          end.reject do |paragraph|
            # DOCX uses a separate paragraph for the trailing page break.
            paragraph.at_xpath("w:r/w:br[@w:type='page']") &&
              !paragraph.at_xpath(".//w:t")
          end.map do |p|
            p.xpath(".//w:t").map(&:text).join.gsub(/\s+/, " ").strip
          end
        end
      end

      def expect_in_order(texts, lines)
        positions = lines.map { |line| texts.index { |t| t.include?(line) } }
        expect(positions).to all(be_a(Integer))
        expect(positions).to eq positions.sort
      end

      it "keeps the lines in order in the presentation XML foreword" do
        xml = Nokogiri::XML(presentation).remove_namespaces!
        texts = xml.xpath("//preface/foreword/p").map(&:text)
        expect_in_order(texts, lines)
      end

      it "renders the lines in order in the HTML foreword" do
        model = Metanorma::Gb::Document::Root.from_xml(presentation)
        html = Nokogiri::HTML(Metanorma::Html::Generator.generate(model))
        paras = html.xpath("//*[@id='fwd']//p").map { |p| p.text.strip }
        expect_in_order(paras, lines)
      end

      it "limits the Word paragraphs checked to the foreword" do
        expect(word_texts).to eq lines
      end

      it "renders the foreword through the DOCX adapter", :aggregate_failures do
        allow(IsoDoc::Gb::Docx::Adapter).to receive(:new).and_call_original
        expect(word_texts).to eq lines
        expect(IsoDoc::Gb::Docx::Adapter).to have_received(:new)
      end

      it "renders the lines in order in the Word foreword" do
        expect_in_order(word_texts, lines)
      end
    end
  end
end
