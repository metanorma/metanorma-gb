# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/metanorma/gb/docx/templates"
require "metanorma/iso/presentation/docx_style_mapping"
require "metanorma/iso/docx"
require "tmpdir"
require "yaml"
require "zip"

# The GB mapping is tested alongside the other GB DOCX specs.
# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Iso::DocxStyleMapping do
  let(:config_path) do
    File.expand_path("../../../data/gb/docx/style_mapping.yml", __dir__)
  end
  let(:mapping) { described_class.new(config_path: config_path) }
  let(:unmapped) { YAML.safe_load_file(config_path).fetch("unmapped") }
  let(:gb_only) { YAML.safe_load_file(config_path).fetch("gb_only") }
  let(:iso_mapping) { described_class.load_default(template: :dis) }

  def read_golden_part(part)
    path = Metanorma::Gb::Docx::Templates.template_path("national")
    Zip::File.open(path) { |zip| Nokogiri::XML(zip.read(part)) }
  end

  %i[paragraph_styles character_styles numbering].each do |section|
    it "accounts for exactly the ISO DIS #{section} keys" do
      mapped = mapping.public_send(section).keys.map(&:to_s)
      accounted = mapped - gb_only.fetch(section.to_s, []) +
        unmapped.fetch(section.to_s)

      iso_keys = iso_mapping.public_send(section).keys.map(&:to_s)
      expect(accounted).to match_array(iso_keys)
    end
  end

  it "maps every GB-only key" do
    mapped = gb_only.keys.flat_map do |section|
      mapping.public_send(section).keys.map(&:to_s)
    end
    expect(mapped).to include(*gb_only.values.flatten)
  end

  it "lists no GB-only key that ISO DIS also has" do
    iso_keys = gb_only.keys.flat_map do |section|
      iso_mapping.public_send(section).keys.map(&:to_s)
    end
    expect(iso_keys).not_to include(*gb_only.values.flatten)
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

  # Keep semantic names independent of the shipped ID mapping: another valid
  # golden ID can still select the wrong style (for example, note => "ac").
  {
    paragraph_styles: {
      title: "标准文件_正文标准名称",
      annex: "标准文件_附录标识",
      foreword: "前言标题",
      foreword_text: "标准文件_段",
      introduction: "标准文件_引言标题",
      bibliography: "标准文件_参考文献标题",
      index: "标准文件_索引标题",
      note: "标准文件_注：",
      note_indent: "标准文件_注：",
      note_continued: "标准文件_注后",
      note_indent_continued: "标准文件_注后",
      example: "标准文件_示例：",
      example_indent: "标准文件_示例：",
      example_indent_continued: "标准文件_示例后续",
      formula: "标准文件_正文公式",
      figure_title: "标准文件_正文图标题",
      figure_title_annex: "标准文件_附录图标题",
      figure_note: "标准文件_注：",
      table_title: "标准文件_正文表标题",
      table_title_annex: "标准文件_附录表标题",
      table_header: "标准文件_表格",
      table_body: "标准文件_表格",
      table_footer: "标准文件_表格",
      table_footnote: "标准文件_图表脚注",
      footnote_text: "标准文件_条文脚注",
      contents_title: "标准文件_目录标题",
      toc_heading: "标准文件_目录标题",
      terms: "标准文件_段",
      alt_terms: "标准文件_段",
      cover_large: "标准文件_文件编号",
      cover_title: "标准文件_文件名称",
      cover_subtitle: "标准文件_封面标准英文名称",
      main_title1: "标准文件_正文标准名称",
      body_text: "标准文件_段",
      normref: "标准文件_段",
      definition: "标准文件_段",
      biblio_entry: "标准文件_参考文献条目",
      list_paragraph: "标准文件_段",
      list_continue1: "标准文件_破折号列项",
      list_continue2: "标准文件_破折号列项（二级）",
      list_continue3: "标准文件_三级项",
      quote: "Quote",
      heading1: "标准文件_章标题",
      annex_heading1: "标准文件_附录章标题",
      heading2: "标准文件_一级条标题",
      annex_heading2: "标准文件_附录一级条标题",
      heading3: "标准文件_二级条标题",
      annex_heading3: "标准文件_附录二级条标题",
      heading4: "标准文件_三级条标题",
      annex_heading4: "标准文件_附录三级条标题",
      heading5: "标准文件_四级条标题",
      annex_heading5: "标准文件_附录四级条标题",
      heading6: "标准文件_五级条标题",
      annex_heading6: "标准文件_附录五级条标题",
      toc1: "toc 1",
      toc2: "toc 2",
      toc3: "toc 3",
      toc4: "toc 4",
      toc5: "toc 5",
      toc6: "toc 6",
      toc7: "toc 7",
      toc8: "目录 91",
    },
    character_styles: {
      hyperlink: "Hyperlink",
      footnote_reference: "footnote reference",
    },
  }.each do |section, names|
    it "documents the name of every mapped #{section} key" do
      expect(mapping.public_send(section).keys)
        .to match_array(names.keys)
    end

    names.each do |key, name|
      it "maps #{section}/#{key} to the golden style named #{name}" do
        id = mapping.public_send(section).fetch(key)
        expect(golden_styles.fetch(id).at_xpath("w:name/@w:val").value)
          .to eq(name)
      end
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
    adapter = Metanorma::Iso::Docx::Adapter.new(
      template_path: Metanorma::Gb::Docx::Templates.template_path("national"),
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
