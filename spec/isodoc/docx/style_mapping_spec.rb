# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/isodoc/gb/docx/templates"
require "isodoc/iso/docx_style_mapping"
require "isodoc/iso/docx"
require "tmpdir"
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
    it "accounts for exactly the ISO DIS #{section} keys" do
      mapped = mapping.public_send(section).keys.map(&:to_s)
      accounted = mapped + unmapped.fetch(section.to_s)

      iso_keys = iso_mapping.public_send(section).keys.map(&:to_s)
      expect(accounted).to match_array(iso_keys)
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

  def terms_presentation
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc"
                 type="presentation" flavor="iso">
        <bibdata type="standard"><language>en</language></bibdata>
        <sections>
          <terms id="terms">
            <fmt-title depth="1">3<tab/>Terms and definitions</fmt-title>
            <term id="widget">
              <fmt-name>3.1</fmt-name>
              <preferred><expression><name>widget</name></expression></preferred>
            </term>
            <term id="gadget">
              <fmt-name>3.2</fmt-name>
              <preferred><expression><name>gadget</name></expression></preferred>
            </term>
          </terms>
        </sections>
      </metanorma>
    XML
  end

  def converted_terms_parts
    adapter = IsoDoc::Iso::Docx::Adapter.new(
      template_path: IsoDoc::Gb::Docx::Templates.template_path("national"),
      style_mapping_config: config_path,
    )
    Dir.mktmpdir("gb-terms") do |dir|
      path = File.join(dir, "terms.docx")
      adapter.convert(terms_presentation, path)
      Zip::File.open(path) do |zip|
        %w[document styles].map do |part|
          Nokogiri::XML(zip.read("word/#{part}.xml"))
        end
      end
    end
  end

  def paragraph_num_id(paragraph, styles, default)
    direct = paragraph.at_xpath("w:pPr/w:numPr/w:numId/@w:val")
    return Integer(direct.value) if direct

    style_id = paragraph.at_xpath("w:pPr/w:pStyle/@w:val")&.value
    effective_num_id(style_id ? styles.fetch(style_id) : default, styles).to_i
  end

  def converted_term_numbering
    document, styles_xml = converted_terms_parts
    styles = styles_xml.xpath("//w:style")
      .to_h { |style| [style.at_xpath("@w:styleId").value, style] }
    default = styles_xml.at_xpath(
      "//w:style[@w:type='paragraph'][@w:default='1']",
    )
    texts = %w[3.1 widget 3.2 gadget]
    document.xpath("//w:body/w:p").filter_map do |paragraph|
      text = paragraph.xpath(".//w:t").text
      next unless texts.include?(text)

      [text, paragraph_num_id(paragraph, styles, default)]
    end
  end

  it "keeps literal term numbers without numbering the designations again" do
    expect(converted_term_numbering)
      .to eq([["3.1", 0], ["widget", 0], ["3.2", 0], ["gadget", 0]])
  end
end
