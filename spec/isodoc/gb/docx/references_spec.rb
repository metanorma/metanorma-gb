# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/isodoc/gb/docx"
require "tmpdir"

RSpec.describe IsoDoc::Gb::Docx::Walker do # rubocop:disable RSpec/SpecFilePathFormat
  let(:body) do
    root = IsoDoc::Gb::Docx::Model::Root.from_xml(xml)
    doc = described_class.new.walk(root, Uniword::Builder::DocumentBuilder.new)
    Nokogiri::XML(doc.model.to_xml).at_xpath("//w:body")
  end

  context "with normative references in a GB document" do
    let(:source) do
      <<~ADOC
        = 测量方法
        :docnumber: 99999
        :language: zh
        :script: Hans
        :scope: national
        :prefix: GB
        :mandate: recommended
        :topic: basic
        :title-main-zh: 测量方法
        :title-main-en: Measurement methods
        :nodoc:
        :no-isobib:
        :no-relaton:

        == 范围

        本文件规定了测量方法。

        [bibliography]
        == 规范性引用文件

        == 要求

        检查仪器。

        == 参考文献

        [bibliography]
        === 国标

        * [[[ref1,GB/T 2]]], _其他_

        [bibliography]
        === 行标

        * [[[ref2,1]]], 作者. _书_
      ADOC
    end
    let(:xml) do
      Dir.mktmpdir("gb-references") do |dir|
        Dir.chdir(dir) do
          semantic = Asciidoctor.convert(source, backend: :gb,
                                                 header_footer: true)
          IsoDoc::Gb::PresentationXMLConvert.new({})
            .convert("references", semantic, true)
        end
      end
    end

    it "numbers the chapters in presentation display order",
       :aggregate_failures do
      chapters = body.xpath("w:p[w:pPr/w:pStyle/@w:val='a3']")
      expect(chapters.map { |para| para.xpath(".//w:t").text })
        .to eq(["范　围", "规范性引用文件", "要　求"])
      expect(chapters.xpath("w:pPr/w:numPr")).to be_empty
    end

    it "uses the unnumbered bibliography title for the wrapper clause",
       :aggregate_failures do
      title = body.at_xpath("w:p[.//w:t='参考文献']/w:pPr")
      expect(title.at_xpath("w:pStyle/@w:val").value).to eq("afc")
      expect(title.xpath("w:numPr")).to be_empty
      expect(body.xpath("w:p[w:pPr/w:pStyle/@w:val='afb']").size).to eq(2)
    end

    it "keeps both group headings below the title without chapter numbers",
       :aggregate_failures do
      groups = body.xpath("w:p[.//w:t='国标' or .//w:t='行标']/w:pPr")
      expect(groups.xpath("w:pStyle/@w:val").map(&:value)).to eq(%w[a0 a0])
      expect(groups.xpath("w:numPr/w:numId/@w:val").map(&:value)).to eq(%w[0 0])
      expect(groups.xpath("w:pageBreakBefore")).to be_empty
    end
  end

  context "with a hidden normative reference" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <sections><references normative="true"><title>规范性引用文件</title>
            <bibitem hidden="true"><biblio-tag>GB/T 9</biblio-tag>
              <note>隐藏说明</note>
            </bibitem>
            <bibitem hidden="false"><biblio-tag>GB/T 2</biblio-tag></bibitem>
          </references></sections>
        </metanorma>
      XML
    end

    it "omits both the hidden entry and its note" do
      expect(body.xpath("w:p//w:t").map(&:text))
        .to eq(["规范性引用文件", "GB/T 2"])
    end
  end

  context "with mixed top-level content" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <sections>
            <p>说明</p>
            <clause displayorder="2"><title>范围</title></clause>
            <clause displayorder="10"><title>要求</title></clause>
            <references displayorder="3" normative="true"><title>引用</title></references>
          </sections>
        </metanorma>
      XML
    end

    it "preserves the leading paragraph when ordering numbered chapters" do
      expect(body.xpath("w:p//w:t").map(&:text)).to eq(%w[说明 范围 引用 要求])
    end
  end

  context "with nested references and bibliography entries" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <sections>
            <references normative="true"><title>规范性引用文件</title>
              <bibitem><biblio-tag>GB/T 1</biblio-tag></bibitem>
              <bibitem><biblio-tag>GB/T 2</biblio-tag></bibitem>
            </references>
          </sections>
          <annex><title>附</title>
            <clause><title>章</title></clause>
            <references normative="true"><title>附录引用文件</title></references>
          </annex>
          <bibliography>
            <clause><title>书目</title>
              <references normative="true"><title>引用文件</title></references>
            </clause>
            <references normative="false"><title>参考文献</title>
              <bibitem><biblio-tag>GB/T 3</biblio-tag></bibitem>
              <bibitem><biblio-tag>GB/T 4</biblio-tag></bibitem>
            </references>
          </bibliography>
        </metanorma>
      XML
    end
    let(:entries) { body.xpath("w:p[w:pPr/w:pStyle/@w:val='afb']") }

    def heading_properties(text)
      props = body.at_xpath("w:p[.//w:t='#{text}']/w:pPr")
      %w[pStyle numPr/w:numId numPr/w:ilvl].map do |path|
        props.at_xpath("w:#{path}/@w:val")&.value
      end
    end

    it "selects the second body numbering level below a bibliography clause" do
      expect(heading_properties("引用文件")).to eq(%w[a0 6 1])
    end

    it "numbers normative references like their sibling annex clause" do
      expect(%w[章 附录引用文件].map { |title| heading_properties(title) })
        .to eq([%w[afff8 15 1], %w[afff8 15 1]])
    end

    it "keeps each afb entry out of the outline and on the current page",
       :aggregate_failures do
      expect(entries.map { |p| p.xpath(".//w:t").text })
        .to eq(["GB/T 1", "GB/T 2", "GB/T 3", "GB/T 4"])
      off = /\A(0|false|off)\z/
      expect(entries.map { |entry| entry_layout(entry) })
        .to all(match([off, off, "9", "both", "0", "0"]))
    end

    def entry_layout(entry)
      paths = %w[pageBreakBefore/@w:val keepNext/@w:val outlineLvl/@w:val
                 jc/@w:val spacing/@w:before spacing/@w:after]
      paths.map do |path|
        entry.at_xpath("w:pPr/w:#{path}")&.value
      end
    end
  end
end
