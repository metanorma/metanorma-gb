# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/isodoc/gb/docx"
require "tmpdir"

RSpec.describe IsoDoc::Gb::Docx::Adapter do # rubocop:disable RSpec/SpecFilePathFormat
  let(:source) do
    File.expand_path("../../../fixtures/gb/docx/presentation.xml", __dir__)
  end
  let(:template) { IsoDoc::Gb::Docx::StyleMapping.template_path }
  let(:document) do
    Dir.mktmpdir("gb-tcs") do |dir|
      path = File.join(dir, "standard.docx")
      described_class.new(template_path: template).convert(source, path)
      Uniword.load(path)
    end
  end
  let(:paragraphs) { document.body.paragraphs }
  let(:styles) do
    document.styles_configuration.styles.to_h do |style|
      [style.styleId, style.name&.val]
    end
  end

  def page_break?(paragraph)
    paragraph.runs.any? do |run|
      Array(run.break).any? { |br| br.type == "page" }
    end
  end

  def styled_text(content)
    content.map { |p| [p.text, styles.fetch(p.style.value)] }
  end

  def expected_cover
    [
      ["ICS 59.060.10, 59.060", "文献分类号"],
      ["CCS W11, W10", "文献分类号"],
      ["GB/T 20223—2026", "封面标准号1"],
      ["部分代替 GB/T 20223-2006", "封面标准代替信息"],
      ["棉短绒", "封面标准名称"],
      ["Cotton linter", "封面标准英文名称"],
      ["ISO 10390-1:2016，IDT", "封面一致性程度标识"],
      ["2026-12-20 发布", "发布日期"],
      ["2027-07-01 实施", "实施日期"],
      ["国家市场监督管理总局", "发布部门"],
    ]
  end

  it "styles the cover fields in order before the first page break" do
    cover = paragraphs.take_while { |para| !page_break?(para) }
    expect(styled_text(cover)).to eq(expected_cover)
  end

  def expected_sections
    [
      %w[目次 目次、标准名称标题], %w[前言 前言、引言标题], %w[引言 前言、引言标题],
      %w[范围 章标题], %w[试验方法 附录标识], %w[取样示例 附录标识],
      %w[参考文献 参考文献、索引标题]
    ]
  end

  it "replaces the template body with the sections in GB order" do
    body = paragraphs.drop_while { |para| !page_break?(para) }.drop(1)
    headings = body.reject do |para|
      page_break?(para) || para.style.value == "afffe"
    end
    expect(styled_text(headings)).to eq(expected_sections)
  end

  it "links the contents entries to the rendered headings",
     :aggregate_failures do
    links = paragraphs.select { |p| p.style&.value == "afffe" }
      .flat_map(&:hyperlinks)
    targets = paragraphs.flat_map(&:bookmark_starts).map(&:name)
    expect(links.map(&:anchor)).to eq(targets.grep(/\A_Toc/))
    expect(links.size).to eq(6)
  end

  context "with a supplied contents title and introduction before foreword" do
    let(:source) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <preface>
            <introduction id="intro"><title>Introduction</title></introduction>
            <clause type="toc"><title>Contents</title></clause>
            <foreword id="fw"><title>Foreword</title></foreword>
          </preface>
        </metanorma>
      XML
    end

    it "orders the preface without a blank cover", :aggregate_failures do
      expect(paragraphs.first.text).to eq("Contents")
      expect(paragraphs.map(&:text).reject(&:empty?))
        .to eq(%w[Contents Foreword Introduction])
    end
  end

  describe "contents order" do
    def entries
      paragraphs.select { |p| p.style&.value == "afffe" }
        .flat_map(&:hyperlinks).map(&:anchor)
    end

    def headings
      paragraphs.flat_map(&:bookmark_starts).map(&:name).grep(/\A_Toc/)
    end

    def presentation(parts)
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          #{parts}
        </metanorma>
      XML
    end

    def bookmarks(*ids)
      ids.map { |id| IsoDoc::Iso::Docx::Context.toc_bookmark_name(id) }
    end

    context "with unranked normative references between ranked clauses" do
      let(:source) do
        presentation(<<~XML)
          <sections>
            <clause id="scope" displayorder="1"><title>范围</title></clause>
            <references id="refs" normative="true"><title>引用</title></references>
            <clause id="rules" displayorder="2"><title>要求</title></clause>
          </sections>
        XML
      end

      it "lists the references where the body renders them",
         :aggregate_failures do
        expect(headings).to eq(bookmarks("scope", "refs", "rules"))
        expect(entries).to eq(headings)
      end
    end

    context "with a ranked paragraph around an unranked section" do
      let(:source) do
        presentation(<<~XML)
          <sections>
            <p displayorder="3">说明</p>
            <clause id="scope"><title>范围</title></clause>
            <clause id="rules" displayorder="2"><title>要求</title></clause>
          </sections>
        XML
      end

      it "counts the paragraph when ordering the entries",
         :aggregate_failures do
        expect(headings).to eq(bookmarks("rules", "scope"))
        expect(entries).to eq(headings)
      end
    end

    context "with bibliography groups ranked against source order" do
      let(:source) do
        presentation(<<~XML)
          <bibliography>
            <references id="second" displayorder="2" normative="false"><title>书目</title></references>
            <references id="first" displayorder="1" normative="false"><title>参考文献</title></references>
          </bibliography>
        XML
      end

      it "lists the groups in display order", :aggregate_failures do
        expect(headings).to eq(bookmarks("first", "second"))
        expect(entries).to eq(headings)
      end
    end

    context "with a preface clause before the foreword" do
      let(:source) do
        presentation(<<~XML)
          <preface>
            <clause id="notice"><title>声明</title><p>正文</p></clause>
            <introduction id="intro"><title>引言</title></introduction>
            <foreword id="fw"><title>前言</title></foreword>
          </preface>
        XML
      end

      it "lists the clause first and the introduction last",
         :aggregate_failures do
        body = paragraphs.map(&:text).reject(&:empty?).last(4)
        expect(body).to eq(%w[声明 正文 前言 引言])
        expect(headings).to eq(bookmarks("notice", "fw", "intro"))
        expect(entries).to eq(headings)
      end
    end
  end
end
