# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/isodoc/gb/docx/templates"
require "isodoc/iso/docx_style_mapping"
require "yaml"
require "zip"

# The GB mapping is tested alongside the other GB DOCX specs.
# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe IsoDoc::Iso::DocxStyleMapping do
  let(:config_path) do
    File.expand_path("../../../data/gb/docx/style_mapping.yml", __dir__)
  end
  let(:mapping) { described_class.new(config_path: config_path) }
  let(:unmapped) { YAML.safe_load_file(config_path).fetch("unmapped") }
  let(:iso_mapping) { described_class.load_default(template: :dis) }

  def read_golden_part(part)
    path = IsoDoc::Gb::Docx::Templates.template_path("national")
    Zip::File.open(path) { |zip| Nokogiri::XML(zip.read(part)) }
  end

  %i[paragraph_styles character_styles numbering].each do |section|
    it "accounts for every ISO DIS #{section} key once", :aggregate_failures do
      mapped = mapping.public_send(section).keys.map(&:to_s)
      accounted = mapped + unmapped.fetch(section.to_s)

      iso_keys = iso_mapping.public_send(section).keys.map(&:to_s)
      expect(accounted).to include(*iso_keys)
      expect(accounted).to eq(accounted.uniq)
    end
  end

  {
    paragraph_styles: "paragraph",
    character_styles: "character",
  }.each do |section, type|
    it "resolves every mapped #{type} style in the golden" do
      ids = read_golden_part("word/styles.xml")
        .xpath("//w:style[@w:type='#{type}']/@w:styleId").map(&:value)
      expect(ids).to include(*mapping.public_send(section).values)
    end
  end

  it "resolves the automatic numbering styles to mapped paragraph styles" do
    expect(mapping.paragraph_styles.values)
      .to include(*mapping.auto_numbered_styles)
  end

  def effective_num_id(style, styles)
    num_id = style.at_xpath("w:pPr/w:numPr/w:numId/@w:val")
    return Integer(num_id.value) if num_id

    parent = style.at_xpath("w:basedOn/@w:val")
    effective_num_id(styles.fetch(parent.value), styles) if parent
  end

  def golden_styles
    read_golden_part("word/styles.xml").xpath("//w:style")
      .to_h { |style| [style.at_xpath("@w:styleId").value, style] }
  end

  def numbered_heading_ids
    styles = golden_styles
    headings = mapping.paragraph_styles.select do |key, _|
      key.match?(/\A(?:annex|(?:annex_)?heading\d+)\z/)
    end
    headings.values.select do |id|
      effective_num_id(styles.fetch(id), styles).to_i.positive?
    end
  end

  it "strips inline numbers from exactly the headings numbered by Word" do
    expect(mapping.auto_numbered_styles).to match_array(numbered_heading_ids)
  end

  it "resolves every configured numId in the golden" do
    ids = read_golden_part("word/numbering.xml")
      .xpath("//w:num/@w:numId").map { |id| Integer(id.value) }
    mapped = mapping.numbering.keys.map { |key| mapping.numbering_id(key) }
    expect(ids).to include(*mapped)
  end
end
