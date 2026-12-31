# frozen_string_literal: true

require_relative "../../spec_helper"
require "zip"

# This spec covers the packaged mapping against its template.
# rubocop:disable-next RSpec/DescribeClass
RSpec.describe "data/gb/style_mapping.yml" do
  subject(:resolver) { Metanorma::Gb::Docx::StyleResolver.new }

  let(:styles) do
    Zip::File.open(Metanorma::Gb::Docx::StyleMapping.template_path) do |zip|
      Nokogiri::XML(zip.read("word/styles.xml"), &:strict)
    end
  end

  it "maps every style ID to the right type in the TCS template" do
    resolver.mapping.each do |section, mapping|
      type = section.delete_suffix("_styles")
      ids = styles.xpath("//w:style[@w:type='#{type}']/@w:styleId").map(&:value)
      expect(mapping.values - ids).to be_empty
    end
  end

  it "resolves the chapter heading by its semantic key" do
    chapter = styles.at_xpath("//w:style[w:name/@w:val='章标题']")
    expect(resolver.lookup(:clause_h1)).to eq(chapter["w:styleId"])
  end

  it "accepts string keys for paragraph styles" do
    expect(resolver.paragraph_style("body_text")).to eq("a")
  end

  it "returns nil for an unknown lookup" do
    expect(resolver.lookup(:missing)).to be_nil
  end

  it "raises for an unknown required paragraph style" do
    expect { resolver.paragraph_style(:missing) }
      .to raise_error(Metanorma::Gb::Docx::Errors::UnknownStyleError, /missing/)
  end
end
