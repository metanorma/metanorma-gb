# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/metanorma/gb/docx/adapter"
require "tmpdir"
require "base64"
require "zip"

# The card places the renderer spec alongside the other DOCX specs.
# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::Docx::CoverRenderer do
  let(:adapter) { Metanorma::Gb::Docx::Adapter.new }
  let(:optional_metadata) do
    <<~XML
      <contributor><role type="issuer"/><organization>
        <name language="en">Sample issuer</name><name language="zh">示例发布部门</name>
      </organization></contributor>
      <relation type="obsoletes"><bibitem>
        <docidentifier type="gb">GB/T 12345—2020</docidentifier>
      </bibitem></relation>
      <relation type="adoptedFrom"><description>identical</description><bibitem>
        <docidentifier type="ISO">ISO 12345:2024</docidentifier>
      </bibitem></relation>
      <ext><gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix>
        <gbmandate>recommended</gbmandate></gbtype>
        <draftcategory>review-discussion</draftcategory>
        <security-classification>公开</security-classification>
      </ext>
    XML
  end

  def style_names(zip)
    Nokogiri::XML(zip.read("word/styles.xml")).xpath("//w:style")
      .to_h do |style|
      [style.at_xpath("@w:styleId").value,
       style.at_xpath("w:name/@w:val")&.value]
    end
  end

  def cover_paragraphs(zip)
    Nokogiri::XML(zip.read("word/document.xml"))
      .xpath("//w:body/w:p").take_while do |paragraph|
      paragraph.at_xpath("w:pPr/w:sectPr").nil?
    end
  end

  def read_cover(path)
    Zip::File.open(path) do |zip|
      styles = style_names(zip)
      cover_paragraphs(zip).map do |paragraph|
        id = paragraph.at_xpath("w:pPr/w:pStyle/@w:val")&.value
        [paragraph.xpath(".//w:t").text, styles.fetch(id)]
      end
    end
  end

  def sample_image
    Base64.decode64(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMC" \
      "AO+aL1sAAAAASUVORK5CYII=",
    )
  end

  def sample_source
    path = File.expand_path("../../fixtures/docx/sample.adoc", __dir__)
    File.read(path).sub(":language: en", ":language: zh")
      .sub(":script: Latn", ":script: Hans")
      .sub(":nodoc:", <<~ATTRIBUTES.strip)
        :nodoc:
        :library-ics: 35.040
        :library-ccs: L 80
        :published-date: 2025-06-01
        :implemented-date: 2026-01-01
      ATTRIBUTES
  end

  def sample_cover
    Dir.mktmpdir("gb-docx-cover") do |dir|
      Dir.chdir(dir) do
        File.write("sample.adoc", sample_source)
        File.binwrite("sample.png", sample_image)
        semantic = Asciidoctor.convert_file(
          "sample.adoc", backend: :gb, header_footer: true, to_file: false
        )
        presentation = Metanorma::Gb::Presentation::XMLConvert.new({})
          .convert("sample", semantic, true)
        adapter.convert(presentation, "sample.docx")
        read_cover("sample.docx")
      end
    end
  end

  def expected_sample_fields
    [
      ["GB 12345.1—2025", "标准文件_文件编号"],
      ["示例 — 国家标准", "标准文件_文件名称"],
      ["Sample — GB document", "封面标准英文名称"],
      ["ICS 35.040", "header"],
      ["CCS L 80", "header"],
      ["2025-06-01 发布", "其他发布日期"],
      ["2026-01-01 实施", "其他实施日期"],
      ["中华人民共和国国家标准", "标准称谓"],
    ]
  end

  it "renders the sample's GB fields in styled cover paragraphs" do
    expect(sample_cover).to include(*expected_sample_fields)
  end

  def bibliography(extra = "", stage: "40")
    adapter.send(:parse_xml, <<~XML).bibdata
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <bibdata type="standard">
          <docidentifier type="gb">GB/T 12345—2025</docidentifier>
          <language current="true">zh</language>
          <status><stage>#{stage}</stage></status>
          #{extra}
        </bibdata>
      </metanorma>
    XML
  end

  def cover_document
    document = Uniword::Builder::DocumentBuilder.new(
      Uniword.load(Metanorma::Gb::Docx::Templates.template_path),
    )
    document.model.body.paragraphs.clear
    document.model.body.element_order = []
    document
  end

  def rendered_cover(bib)
    document = cover_document
    described_class.new.render(bib, document)
    Dir.mktmpdir("gb-cover-fields") do |dir|
      path = File.join(dir, "cover.docx")
      Uniword::DocumentWriter.new(document.model).save(path)
      read_cover(path)
    end
  end

  def expected_optional_fields
    [
      ["代替 GB/T 12345—2020", "标准文件_替换文件编号"],
      ["ISO 12345:2024，IDT", "封面标准英文名称"],
      ["（送审讨论稿）", "封面标准文稿类别"],
      ["示例发布部门", "标准文件_标准部门"],
      ["密级：公开", "标准文件_封面密级"],
    ]
  end

  it "renders optional GB cover fields with their styles" do
    expect(rendered_cover(bibliography(optional_metadata)))
      .to include(*expected_optional_fields)
  end

  it "uses the stage's draft category when no explicit category is supplied" do
    expect(rendered_cover(bibliography))
      .to include(["（送审稿）", "封面标准文稿类别"])
  end

  it "omits absent fields and draft categories for published documents" do
    cover = rendered_cover(bibliography(stage: "60"))
    expect(cover.map(&:last)).to contain_exactly(
      "标准称谓", "标准文件_文件编号", "标准文件_标准部门"
    )
  end

  it "ignores an explicit draft category after publication" do
    cover = rendered_cover(bibliography(optional_metadata, stage: "60"))
    expect(cover.map(&:last)).not_to include("封面标准文稿类别")
  end

  it "renders nothing without bibliographic data" do
    expect(rendered_cover(nil)).to be_empty
  end
end
