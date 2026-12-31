# frozen_string_literal: true

require_relative "../../../spec_helper"
require "metanorma/gb/docx"
require "tmpdir"
require "yaml"
require "zip"

# The bilingual GB sample, rendered from AsciiDoc through the GB DOCX
# adapter: every SET 2025 block style the sample uses must reach
# word/document.xml as a pStyle.
#
# Not covered yet, each with its owner:
# - English captions and notes (metanorma-standoc#1477): the sample's
#   captions and notes are Chinese only;
# - the body figure image paragraph: no construct key names its style.
RSpec.describe Metanorma::Gb::Docx::Adapter do # rubocop:disable RSpec/SpecFilePathFormat
  let(:constructs) { load_data("style_mapping").fetch("constructs") }
  let(:inventory) do
    template = Metanorma::Gb::Presentation::Set2025.template_for("national")
    load_data("style_inventory").fetch("templates")
      .find { |entry| entry.fetch("file") == template.file }.fetch("styles")
  end

  let(:document_xml) do
    source = File.read(
      File.expand_path("../../../fixtures/set2025_blocks.adoc", __dir__),
    )
    Dir.mktmpdir("set2025-blocks") do |dir|
      Dir.chdir(dir) do
        semantic = Asciidoctor.convert(source, backend: :gb,
                                               header_footer: true)
        presentation = Metanorma::Gb::Presentation::XMLConvert.new({})
          .convert("blocks", semantic, true)
        described_class.new.convert(presentation, "blocks.docx")
        Nokogiri::XML(
          Zip::File.open("blocks.docx") { |zip| zip.read("word/document.xml") },
        )
      end
    end
  end

  # The body text, from the body title on: the cover and the table of
  # contents come before it.
  let(:body) do
    paragraphs = document_xml.xpath("//w:body//w:p", ns).to_a
    start = paragraphs.index do |p|
      style_ids("body/title").include?(p_style(p))
    end
    paragraphs.drop(start || paragraphs.size)
  end

  # Construct key => the text of the one body paragraph carrying its style.
  def body_styles
    {
      "body/title" => "测量方法",
      "clause/title[1]" => "测量步骤",
      "p" => "仪器给出的数值。",
      "term[1]" => "3.1",
      "note[numbered]" => "校准仪器。",
      "note[numbered]/p" => "检查校准日期。",
      "example" => "取三个试样。",
      "ol/li[letter]" => "准备试样。",
      "figure/name" => /装置示意图\z/,
      "table/name" => /测量记录\z/,
      "table//p" => "试样 45",
      "table/footnote" => /首次读数。\z/,
      "bibliography/title" => "参考文献",
      "bibliography/bibitem" => /测量指南\z/,
      "indexsect/title" => "索引",
      "indexsect/index" => /Calibration/,
    }
  end

  def ns
    { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" }
  end

  def load_data(name)
    YAML.safe_load_file(
      File.expand_path("../../../../data/gb/#{name}.yml", __dir__),
    )
  end

  # The template style ids the canonical map names for a construct key.
  def style_ids(construct, type = "paragraph")
    inventory.filter_map do |style|
      next unless style.fetch("type") == type
      next unless Array(constructs[style.fetch("name")]).include?(construct)

      style.fetch("id")
    end
  end

  def p_style(paragraph)
    paragraph.at_xpath("w:pPr/w:pStyle/@w:val", ns)&.value
  end

  def text(paragraph)
    paragraph.xpath(".//w:t", ns).map(&:text).join
  end

  def matching(pattern)
    body.select { |p| pattern === text(p) } # rubocop:disable Style/CaseEquality
  end

  def expect_style(construct, paragraphs)
    allowed = style_ids(construct)
    expect(allowed).not_to be_empty, "#{construct} names no template style"
    matcher = satisfy("be a #{construct} style") { |id| allowed.include?(id) }
    expect(paragraphs.map { |p| p_style(p) }).to match([matcher])
  end

  def term_source_styles
    source = matching(/\A［来源：/).fetch(0)
    source.xpath("w:r/w:rPr/w:rStyle/@w:val", ns).map(&:value)
  end

  def header_row
    document_xml.xpath("//w:tr[w:trPr/w:tblHeader]//w:t", ns).map(&:text)
  end

  def index_letter
    title = matching("索引").fetch(0)
    body[body.index(title) + 1]
  end

  # Every styled body paragraph but the figure image, which has no
  # construct key (not covered yet).
  def uncovered_styles
    covered = [*body_styles.keys, "indexsect/letter"]
      .flat_map { |key| style_ids(key) }
    body.reject { |p| p.at_xpath(".//w:drawing", ns) }
      .map { |p| p_style(p) }.uniq - covered
  end

  it "applies the template style of every construct the sample uses",
     :aggregate_failures do
    body_styles.each { |key, pattern| expect_style(key, matching(pattern)) }
    expect_style("indexsect/letter", [index_letter])
    expect(uncovered_styles).to be_empty
  end

  it "keeps the term source, table header and bilingual term",
     :aggregate_failures do
    expect(term_source_styles)
      .to include(*style_ids("term/termsource", "character"))
    expect(header_row).to eq(%w[项目 结果])
    expect(body.map { |p| text(p) }).to include("测量值", "Measurement value")
  end
end
