# frozen_string_literal: true

require_relative "../../../spec_helper"
require "yaml"

# This contract checks template data before the renderer is wired.
# rubocop:disable RSpec/DescribeClass
RSpec.describe "SET 2025 index paragraph styles" do # rubocop:disable RSpec/MultipleDescribes
  # rubocop:enable RSpec/DescribeClass
  let(:data_dir) { File.expand_path("../../../../data/gb", __dir__) }
  let(:constructs) do
    YAML.safe_load_file(File.join(data_dir, "style_mapping.yml"))
      .fetch("constructs")
  end
  let(:templates) do
    YAML.safe_load_file(File.join(data_dir, "style_inventory.yml"))
      .fetch("templates")
  end

  {
    "标准文件_索引标题" => "indexsect/title",
    "标准文件_索引字母" => "indexsect/letter",
    "标准文件_索引项" => "indexsect/index",
  }.each do |name, construct|
    it "maps #{construct} to #{name}" do
      expect(constructs.fetch(name)).to eq(construct)
    end

    it "provides a paragraph style ID for #{name} in every template" do
      style = a_hash_including("name" => name, "type" => "paragraph",
                               "id" => a_string_matching(/\S/))
      expect(templates.map { |template| template.fetch("styles") })
        .to all(include(style))
    end
  end
end

require_relative "../../../../lib/metanorma/gb/docx/renderers/indexsect_renderer"

RSpec.describe Metanorma::Gb::Docx::Renderers::IndexsectRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  let(:document) { Uniword::Builder::DocumentBuilder.new }
  let(:context) { Metanorma::Iso::Docx::Context.new }
  let(:section) do
    Nokogiri::XML(<<~XML).root
      <indexsect xmlns="https://www.metanorma.org/ns/gb">
        <fmt-title>索引</fmt-title>
        <ul><li id="a">apple, <xref target="clause1" pagenumber="true"/><ul><li>zest<ul><li>seed</li></ul></li></ul></li><li id="e1"><em>éclair</em></li><li id="e2">Eagle</li></ul>
      </indexsect>
    XML
  end
  let(:renderer) do
    mapping = Metanorma::Iso::DocxStyleMapping.new(template: :dis)
    resolver = Metanorma::Iso::Docx::StyleResolver.new(mapping, context)
    inline = Metanorma::Iso::Docx::InlineRenderer.new(context, resolver, document)
    described_class.new(inline_renderer: inline, context: context)
  end
  let(:groups) { Metanorma::Gb::Docx::Renderers::IndexGroups.new(section) }

  def ns
    Set2025::DocxPackage::NAMESPACES
  end

  def output
    Nokogiri::XML(document.model.to_xml)
  end

  def paragraphs
    output.xpath("//w:body/w:p", ns)
  end

  def style_id(name)
    YAML.safe_load_file("data/gb/style_inventory.yml")
      .fetch("templates").first.fetch("styles")
      .find { |style| style.fetch("name") == name }.fetch("id")
  end

  it "extracts the presentation title" do
    expect(groups.title.text).to eq("索引")
  end

  it "folds accents and ignores nested entries when grouping" do
    expect(groups.groups.map { |group| group[:letter] }).to eq(%w[A E])
  end

  it "retains the primary nodes in document order" do
    expect(groups.groups.flat_map { |group| group[:entries] })
      .to eq(section.xpath("./xmlns:ul/xmlns:li").to_a)
  end

  it "retains nested nodes inside their primary entry" do
    primary = groups.groups.first[:entries].first
    expect(primary.at_xpath("./xmlns:ul/xmlns:li").text).to eq("zestseed")
  end

  it "renders title, letters and all entry levels in order" do
    renderer.render(section, document)
    expect(paragraphs.map { |p| p.xpath(".//w:t", ns).text })
      .to eq(["索引", "A", "apple, ", "zest", "seed", "E", "éclair", "Eagle"])
  end

  it "uses the template styles for title, letters and entries" do
    renderer.render(section, document)
    styles = %w[标题 字母 项 项 项 字母 项 项].map { |s| style_id("标准文件_索引#{s}") }
    expect(paragraphs.map { |p| p.at_xpath("w:pPr/w:pStyle/@w:val", ns).value })
      .to eq(styles)
  end

  it "preserves page references as Word fields" do
    renderer.render(section, document)
    expect(output.xpath("//w:fldSimple/@w:instr", ns).map(&:value))
      .to eq([" PAGEREF #{context.bookmark_name('clause1')} \\h "])
  end

  it "preserves inline emphasis" do
    renderer.render(section, document)
    expect(paragraphs[6].at_xpath("w:r/w:rPr/w:i", ns)).not_to be_nil
  end

  it "starts a new group on each boundary without sorting" do
    section.at_xpath("./xmlns:ul").add_child("<li>apple again</li>")
    expect(groups.groups.map { |group| group[:letter] }).to eq(%w[A E A])
  end

  it "handles an empty index" do
    section.at_xpath("./xmlns:ul").children.remove
    renderer.render(section, document)
    expect(output.xpath("//w:body/w:p//w:t", ns).text).to eq("索引")
  end
end
