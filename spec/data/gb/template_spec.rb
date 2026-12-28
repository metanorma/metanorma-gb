# frozen_string_literal: true

require_relative "../../spec_helper"
require "uniword"

# This spec covers the packaged file itself.
# rubocop:disable-next RSpec/DescribeClass
RSpec.describe "data/gb/template.docx" do
  let(:path) { File.expand_path("../../../data/gb/template.docx", __dir__) }
  let(:document) { Uniword.load(path) }

  it "loads the cover and chapter styles in Uniword" do
    names = document.styles_configuration.styles.map { |style| style.name&.val }
    expect(names).to include("章标题", "封面标准名称", "一级条标题", "文献分类号")
  end

  def read_part(part)
    Zip::File.open(path) do |zip|
      Nokogiri::XML(zip.read(part), &:strict)
    end
  end

  def named_styles
    catalog = File.expand_path("../../../reference-docs/gb-tcs2010/styles.txt",
                               __dir__)
    File.foreach(catalog, chomp: true).filter_map do |line|
      id, name = line.split("\t")
      [id, name] if name
    end.to_h
  end

  it "preserves the named TCS styles and their IDs" do
    styles = read_part("word/styles.xml").xpath("//w:style").to_h do |style|
      [style["w:styleId"], style.at_xpath("w:name")["w:val"]]
    end
    expect(styles).to include(named_styles)
  end

  it "leaves the cover form editable" do
    settings = read_part("word/settings.xml")
    expect(settings.xpath("//w:documentProtection")).to be_empty
  end
end
