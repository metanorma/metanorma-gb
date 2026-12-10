# frozen_string_literal: true

require_relative "../../../spec_helper"
require "isodoc/gb/docx/renderers/table_renderer"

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
end
