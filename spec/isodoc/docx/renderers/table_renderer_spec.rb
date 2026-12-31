# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/isodoc/gb/docx/renderers/table_renderer"

# The card specifies this path for the GB renderer spec.
RSpec.describe IsoDoc::Gb::Docx::Renderers::TableRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  let(:context) { IsoDoc::Iso::Docx::Context.new }
  let(:resolver) do
    IsoDoc::Iso::Docx::StyleResolver.new(
      IsoDoc::Iso::DocxStyleMapping.new, context
    )
  end
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:renderer) do
    inline_renderer = IsoDoc::Iso::Docx::InlineRenderer.new(context, resolver,
                                                            document)
    described_class.new(resolver: resolver, context: context,
                        inline_renderer: inline_renderer, walker: nil)
  end
  let(:xml) do
    render_table(<<~XML)
      <thead>
        <tr><th colspan="2">Group</th></tr>
        <tr><th rowspan="2">First</th><th>Second</th></tr>
        <tr><th>Third</th></tr>
      </thead>
      <tbody>
        <tr><th>Body heading</th><td>A</td></tr>
        <tr><td>B</td><td>C</td></tr>
      </tbody>
      <tfoot><tr><td colspan="2">Footer</td></tr></tfoot>
    XML
  end

  def namespaces
    Set2025::DocxPackage::NAMESPACES
  end

  def render_table(content)
    table = Metanorma::Document::Components::Tables::TableBlock.from_xml(
      "<table xmlns='https://www.metanorma.org/ns/standoc'>#{content}</table>",
    )
    yield table if block_given?
    renderer.render(table, document)
    Nokogiri::XML(document.model.to_xml)
  end

  it "marks every header row as repeating in WordprocessingML" do
    expect(xml.xpath("//w:tr[w:trPr/w:tblHeader]/w:tc//w:t", namespaces)
      .map(&:text)).to eq(%w[Group First Second Third])
  end

  it "enables the repeating header flags" do
    expect(xml.xpath("//w:tblHeader/@w:val", namespaces)
      .map(&:value)).to eq(%w[1 1 1])
  end

  it "leaves body and footer rows without a repeating header flag" do
    expect(xml.xpath("//w:tr[not(w:trPr/w:tblHeader)]/w:tc//w:t", namespaces)
      .map(&:text)).to eq(["Body heading", "A", "B", "C", "Footer"])
  end

  it "does not invent a header for a table without thead" do
    result = render_table("<tbody><tr><th>Body heading</th></tr></tbody>")
    expect(result.xpath("//w:tblHeader", namespaces)).to be_empty
  end

  it "preserves the source cell count without adding a unit cell" do
    expect(xml.xpath("//w:tr", namespaces).map do |row|
      row.xpath("w:tc", namespaces).size
    end).to eq([1, 2, 2, 2, 2, 1])
  end

  it "preserves the merged header columns" do
    expect(xml.xpath("//w:tr[1]/w:tc/w:tcPr/w:gridSpan/@w:val", namespaces)
      .map(&:value)).to eq(["2"])
  end

  it "preserves the merged header rows", :aggregate_failures do
    expect(xml.xpath("//w:tr[2]/w:tc[1]/w:tcPr/w:vMerge/@w:val", namespaces)
      .map(&:value)).to eq(["restart"])
    expect(xml.xpath("//w:tr[3]/w:tc[1]/w:tcPr/w:vMerge", namespaces).size)
      .to eq(1)
  end

  context "with SET 2025 table content" do
    def content
      <<~XML
        <name>数据</name>
        <thead><tr><th>项目</th><th>数值</th></tr></thead>
        <tbody><tr><td><p>甲</p><p>乙</p></td><td>1<fn reference="a"><p>脚注</p><p>脚注说明</p></fn></td></tr></tbody>
        <tfoot><tr><td colspan="2">合计</td></tr></tfoot>
      XML
    end

    def styled_xml
      render_table(content)
    end

    def inventory
      YAML.safe_load_file("data/gb/style_inventory.yml").fetch("templates")
        .first.fetch("styles")
    end

    def style_id(name)
      inventory.find { |style| style.fetch("name") == name }.fetch("id")
    end

    def paragraphs(result)
      result.xpath("//w:p", namespaces).map do |para|
        [para.at_xpath("w:pPr/w:pStyle/@w:val", namespaces)&.value,
         para.xpath(".//w:t", namespaces).text]
      end
    end

    def expected_paragraphs
      cell_style = style_id("标准文件_表格")
      [
        [style_id("标准文件_正文表标题"), "数据"],
        [cell_style, "项目"], [cell_style, "数值"],
        [cell_style, "甲"], [cell_style, "乙"], [cell_style, "1a"],
        [cell_style, "合计"],
        [style_id("标准文件_图表脚注"), "a 脚注"],
        [style_id("图表脚注说明"), "脚注说明"]
      ]
    end

    it "styles the caption, cell paragraphs and footnotes in source order" do
      expect(paragraphs(styled_xml)).to eq(expected_paragraphs)
    end

    def bilingual_table
      captions = <<~XML
        <fmt-name language="zh">表 1 — 数据</fmt-name>
        <fmt-name language="en">Table 1 — Data</fmt-name>
      XML
      Lutaml::Model::AdapterScope.with(xml: :nokogiri) do
        render_table(content.sub("</name>", "</name>#{captions}"))
      end
    end

    it "styles the Chinese and English formatted captions separately" do
      expected = [
        [style_id("标准文件_正文表标题"), "表 1 — 数据"],
        [style_id("标准文件_正文英文表标题"), "Table 1 — Data"],
      ]
      expect(paragraphs(bilingual_table).first(2)).to eq(expected)
    end

    it "uses the annex caption style in annexes" do
      result = context.with_annex { render_table(content) }
      expect(paragraphs(result).first)
        .to eq([style_id("标准文件_附录表标题"), "数据"])
    end

    def formatted_table
      render_table(content.sub("</name>",
                               "</name><fmt-name>表 1 — 数据</fmt-name>"))
    end

    it "keeps the formatted caption" do
      expect(paragraphs(formatted_table).first)
        .to eq([style_id("标准文件_正文表标题"), "表 1 — 数据"])
    end

    def table_without_language_reader
      model = Class.new(Lutaml::Model::Serializable) do
        attribute :text, :string, collection: true
      end
      render_table(content) do |table|
        caption = model.new(text: ["表 1 — 数据"])
        allow(table).to receive(:fmt_name).and_return(caption)
      end
    end

    it "renders a formatted caption without a language reader" do
      expect(paragraphs(table_without_language_reader).first)
        .to eq([style_id("标准文件_正文表标题"), "表 1 — 数据"])
    end

    it "suppresses template autonumbering for a formatted caption" do
      expect(formatted_table.at_xpath(
        "//w:body/w:p/w:pPr/w:numPr/w:numId/@w:val", namespaces
      ).value).to eq("0")
    end

    it "does not assign a paragraph style as a table style" do
      expect(styled_xml.xpath("//w:tblStyle", namespaces)).to be_empty
    end

    it "keeps the footnotes in one full-width non-repeating row",
       :aggregate_failures do
      row = styled_xml.xpath("//w:tr", namespaces).last
      expect(row.xpath("w:tc", namespaces).size).to eq(1)
      expect(row.at_xpath("w:tc/w:tcPr/w:gridSpan/@w:val", namespaces).value)
        .to eq("2")
      expect(row.xpath("w:trPr/w:tblHeader", namespaces)).to be_empty
    end

    it "uses repeating headers without inventing continuation captions",
       :aggregate_failures do
      result = styled_xml
      expect(result.xpath("//w:tblHeader", namespaces).size).to eq(1)
      expect(paragraphs(result).map(&:first))
        .not_to include(style_id("标准文件_表格续"))
      expect(result.xpath("//w:body/w:p", namespaces).size).to eq(1)
    end
  end
end
