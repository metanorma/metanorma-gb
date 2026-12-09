# frozen_string_literal: true

# The SET 2025 profile data stays in sync with the binaries it was derived
# from (metanorma-gb#237):
#
# * data/gb/style_inventory.yml and data/gb/numbering.yml equal a fresh
#   extraction from the six templates under reference-docs/gb-set2025/, so a
#   template revision cannot land unnoticed.
# * data/gb/style_mapping.yml lists every extracted style exactly once and
#   names no construct outside its vocabulary.
#
# Both inventories feed the gb-2020 DocumentStyle profile
# (metanorma/standoc-models#62).

require_relative "../../spec_helper"
require "digest"
require "yaml"
require_relative "../../../scripts/extract_word_styles"

RSpec.describe Set2025 do
  let(:inventory) { YAML.load_file(Set2025::INVENTORY_PATH) }
  let(:numbering) { YAML.load_file(Set2025::NUMBERING_PATH) }
  let(:mapping) { Set2025::Mapping.load }
  let(:templates) { inventory["templates"] }
  let(:template_keys) { templates.map { |template| template["key"] } }
  let(:mapped_names) { mapping["constructs"].keys }
  let(:mapped_ids) { mapped_names.to_h { |name| [name, ids_of(name).first] } }
  let(:first_name) { mapped_names.first }
  let(:style_names) do
    templates.flat_map { |template| template["styles"].map { |style| style["name"] } }.uniq
  end

  def style_of(key, name)
    template = templates.find { |candidate| candidate["key"] == key }
    template["styles"].find { |style| style["name"] == name }
  end

  # The level definition a style's numbering resolves to in one template.
  def level_of(key, name)
    style = style_of(key, name)
    template = templates.find { |candidate| candidate["key"] == key }
    numbering_of = numbering["templates"].find { |candidate| candidate["key"] == key }
    num_pr = Set2025::Inventory.num_pr(template, style)
    Set2025::NumberingFile.level_definition(numbering_of, num_pr["num_id"],
      num_pr["ilvl"] || "0", style_id: style["id"])
  end

  describe "data/gb/style_inventory.yml" do
    it "equals a fresh extraction from the six templates" do
      expect(inventory).to eq(Set2025::Inventory.page)
    end

    it "lists every template of the directory once, in routing order" do
      expect(templates.map { |template| template["file"] })
        .to eq(Set2025::TEMPLATES.map(&:file))
      expect(Dir.children(Set2025::TEMPLATES_DIR).sort)
        .to eq(templates.map { |template| template["file"] }.sort)
    end

    it "pins the golden bytes of each template" do
      templates.each do |template|
        path = File.join(Set2025::TEMPLATES_DIR, template["file"])
        expect(Digest::SHA256.file(path).hexdigest).to eq(template["sha256"])
      end
    end

    it "carries 229 or 230 styles per template and counts them by type" do
      templates.each do |template|
        expect(template["styles"].size).to be_between(229, 230)
        expect(template["style_counts"]["paragraph"]).to eq(195)
        expect(template["style_counts"].values.sum).to eq(template["styles"].size)
      end
    end

    it "gives a style name the same styleId in every template defining it" do
      style_names.each do |name|
        ids = template_keys.map { |key| style_of(key, name) }
          .compact.map { |style| style["id"] }
        expect(ids.uniq.size).to eq(1), "#{name} carries more than one styleId"
      end
    end

    it "resolves every numbered style to a level of its own template" do
      templates.each do |template|
        numbering_of = numbering["templates"].find do |candidate|
          candidate["key"] == template["key"]
        end
        template["styles"].each do |style|
          num_pr = Set2025::Inventory.num_pr(template, style)
          next if num_pr["num_id"].nil? || num_pr["num_id"] == "0"

          level = Set2025::NumberingFile.level_definition(numbering_of,
            num_pr["num_id"], num_pr["ilvl"] || "0", style_id: style["id"])
          expect(level).not_to be_nil,
            "#{style['name']} in #{template['key']} resolves to no level"
        end
      end
    end
  end

  describe "data/gb/numbering.yml" do
    it "equals a fresh extraction from the six templates" do
      expect(numbering).to eq(Set2025::NumberingFile.page)
    end

    it "binds one clause ladder per template, chapter to fifth-level clause" do
      ladder = {
        "标准文件_章标题" => "%1%2　",
        "标准文件_一级条标题" => "%1%2.%3　",
        "标准文件_二级条标题" => "%1%2.%3.%4　",
        "标准文件_三级条标题" => "%1%2.%3.%4.%5　",
        "标准文件_四级条标题" => "%1%2.%3.%4.%5.%6　",
        "标准文件_五级条标题" => "%1%2.%3.%4.%5.%6.%7　",
      }
      template_keys.each do |key|
        ladder.each do |name, text|
          expect(level_of(key, name)["text"]).to eq(text), "#{name} in #{key}"
        end
      end
    end

    it "gives each list and label style its marker, in every template" do
      # style name => the [numFmt, lvlText] of the level the style resolves to
      markers = {
        "标准文件_破折号列项" => ["none", "——"],
        "标准文件_数字编号列项" => ["decimal", "%1)"],
        "标准文件_字母编号列项（一级）" => ["lowerLetter", "%1)"],
        "标准文件_大写罗马数字编号列项" => ["upperRoman", "%1)"],
        "标准文件_小写罗马数字编号列项" => ["lowerRoman", "%1)"],
        "标准文件_方框数字列项" => ["decimal", "[%1]"],
        "标准文件_参考文献条目" => ["decimal", "[%1]"],
        "标准文件_注：" => ["none", "%1注："],
        "标准文件_注×：" => ["decimal", "注%1："],
        "标准文件_示例：" => ["none", "%1示例："],
        "标准文件_示例×：" => ["decimal", "示例%1："],
        "标准文件_附录标识" => ["upperLetter", "附录%1"],
        "标准文件_附录英文标识" => ["upperLetter", "附 录(Annex) %1"],
        "标准文件_正文图标题" => ["decimal", "图%1　"],
        "标准文件_正文表标题" => ["decimal", "表%1　"],
        "标准文件_正文英文图标题" => ["decimal", "Figure %1　"],
        "标准文件_正文英文表标题" => ["decimal", "Table %1　"],
        "标准文件_图表脚注" => ["lowerLetter", "%1"],
      }
      template_keys.each do |key|
        markers.each do |name, (format, text)|
          level = level_of(key, name)
          expect([level["format"], level["text"]]).to eq([format, text]),
            "#{name} in #{key}"
        end
      end
    end
  end

  describe "data/gb/style_mapping.yml" do
    {
      "标准文件_一致程度" => "cover/conformity",
      "封面一致性程度标识" => "cover/conformity",
      "封面标准文稿编辑信息" => "cover/draft-metadata",
      "封面正文" => "cover/p",
      "封面标准英文名称" => "cover/title[@language=en]",
    }.each do |name, construct|
      it "preserves the established cover assignment for #{name}" do
        expect(mapping.fetch("constructs")).to include(name => construct)
      end
    end

    it "keeps Normal as a non-emitted default", :aggregate_failures do
      expect(mapping.fetch("not_emitted")).to have_key("Normal")
      expect(mapping.fetch("constructs")).not_to have_key("Normal")
    end

    it "preserves the cover body vocabulary", :aggregate_failures do
      vocabulary = mapping.fetch("construct_vocabulary")
      body = "a generic cover body paragraph " \
             "(e.g. the D.1 patent solicitation on draft covers)"
      expect(vocabulary).not_to have_key("cover/patent-notice")
      expect(vocabulary.fetch("cover/p")).to eq(body)
    end

    it "lists every style of every template exactly once" do
      names = Set2025::Mapping.entries(mapping).map(&:first)
      repeated = names.tally.select { |_name, count| count > 1 }
      expect(repeated).to be_empty, "listed under several buckets: #{repeated.keys}"
      expect(names.sort).to eq(style_names.sort)
    end

    it "maps each style to a construct of the vocabulary, and defines only used constructs" do
      vocabulary = mapping["construct_vocabulary"].keys
      used = Set2025::Mapping.used_constructs(mapping)
      unknown = used.reject { |construct| Set2025::Mapping.known?(construct, vocabulary) }
      unused = vocabulary.reject do |pattern|
        used.any? { |construct| Set2025::Mapping.matches?(construct, pattern) }
      end
      expect(unknown).to be_empty, "constructs missing from the vocabulary: #{unknown}"
      expect(unused).to be_empty, "vocabulary entries no style uses: #{unused}"
    end

    # The styleIds the inventory gives a name across the templates.
    def ids_of(name)
      template_keys.filter_map { |key| style_of(key, name)&.fetch("id") }.uniq
    end

    # The mapped names that resolve to no style, to several styleIds, or to a
    # styleId other than the one expected for them.
    def unresolved_styles(names, expected_ids)
      names.reject { |name| ids_of(name) == [expected_ids[name]] }
    end

    it "gives every mapped style its styleId through the inventory" do
      expect(unresolved_styles(mapped_names, mapped_ids)).to be_empty
    end

    it "reports a mapped style with a misspelled name" do
      misspelled = ["#{first_name}x"] + mapped_names.drop(1)
      expect(unresolved_styles(misspelled, mapped_ids))
        .to eq(["#{first_name}x"])
    end

    it "reports a mapped style with a wrong styleId" do
      wrong = mapped_ids.merge(first_name => "#{mapped_ids[first_name]}x")
      expect(unresolved_styles(mapped_names, wrong)).to eq([first_name])
    end

    it "maps the clause ladder onto consecutive outline levels" do
      %w[标准文件_章标题 标准文件_一级条标题 标准文件_二级条标题
         标准文件_三级条标题 标准文件_四级条标题 标准文件_五级条标题]
        .each_with_index do |name, index|
        expect(mapping["constructs"][name]).to eq("clause/title[#{index + 1}]")
        expect(style_of("national", name)["outline_level"]).to eq(index.to_s)
      end
    end

    it "numbers the annex clauses A.1, A.1.1 … through their own list" do
      annexes = %w[标准文件_附录一级条标题 标准文件_附录二级条标题
                   标准文件_附录三级条标题 标准文件_附录四级条标题
                   标准文件_附录五级条标题]
      texts = ["%1.%2　", "%1.%2.%3　", "%1.%2.%3.%4　",
               "%1.%2.%3.%4.%5　", "%1.%2.%3.%4.%5.%6　"]
      annexes.zip(texts).each_with_index do |(name, text), index|
        expect(mapping["constructs"][name]).to eq("annex/clause/title[#{index + 2}]")
        expect(level_of("national", name)["text"]).to eq(text)
      end
    end
  end
end

RSpec.describe Set2025::CoverLayout do
  let(:cover_layout) { YAML.load_file(Set2025::COVER_LAYOUT_PATH) }
  let(:mapping) { Set2025::Mapping.load }

  it "equals a fresh extraction from the six templates" do
    expect(cover_layout).to eq(described_class.page)
  end

  {
    "national" => {
      1 => "点击此处添加ICS号",
      11 => "点击此处添加标准名称的英文译名",
    },
    "local" => { 1 => "点击此处添加ICS号", 3 => "点击此处添加CCS号" },
    "sector" => { 1 => "点击此处添加ICS号" },
    "group" => { 6 => "T/XXX XXXX—XXXX" },
  }.each do |key, defaults|
    it "recovers blank text field defaults on the #{key} cover" do
      covers = described_class.page.fetch("templates")
      cover = covers.find { |template| template.fetch("key") == key }
      paragraphs = cover.fetch("paragraphs")
      actual = defaults.keys.to_h { |i| [i, paragraphs.fetch(i).fetch("text")] }
      expect(actual).to eq(defaults)
    end
  end

  it "lists all six templates in routing order" do
    identities = cover_layout.fetch("templates").map do |template|
      template.values_at("key", "file")
    end
    expect(identities).to eq(Set2025::TEMPLATES.map { |t| [t.key, t.file] })
  end

  {
    "draft category" => ["草案版次选择", []],
    "patent notice" => [
      "在提交反馈意见时，请将您知道的相关专利连同支持性文件一并附上。",
      ["enterprise"],
    ],
  }.each do |label, (option, excluded)|
    context "with the #{label} dropdown" do
      let(:covers_with_option) do
        described_class.page.fetch("templates").filter_map do |cover|
          paragraph = cover.fetch("paragraphs").find do |record|
            record.fetch("dropdowns", []).any? do |dropdown|
              dropdown.fetch("options")[1] == option &&
                dropdown.fetch("result") == "1"
            end
          end
          [cover.fetch("key"), paragraph.fetch("name")] if paragraph
        end
      end

      it "preserves the option and result in the expected covers" do
        expected = (Set2025::TEMPLATES.map(&:key) - excluded)
          .map { |key| [key, "封面标准英文名称"] }
        expect(covers_with_option).to eq(expected)
      end
    end
  end

  {
    "English title" => /标准名称的英文译名/,
    "conformity" => /与国际标准一致性程度的标识/,
    "draft completion" => /本草案完成时间/,
  }.each do |label, placeholder|
    context "with the #{label} placeholder" do
      let(:paragraphs) do
        cover_layout.fetch("templates")
          .flat_map { |template| template.fetch("paragraphs") }
          .select { |paragraph| placeholder.match?(paragraph.fetch("text")) }
      end

      it "occurs in the extracted covers" do
        expect(paragraphs).not_to be_empty
      end

      it "records the paragraph style used in the binaries" do
        expect(paragraphs.map { |paragraph| paragraph.fetch("name") }.uniq)
          .to eq(["封面标准英文名称"])
      end
    end
  end

  context "with established cover styles unused by the static templates" do
    let(:add_in_styles) do
      %w[封面标准文稿编辑信息 标准文件_一致程度 封面一致性程度标识 封面正文]
    end
    let(:names) do
      cover_layout.fetch("templates")
        .flat_map { |template| template.fetch("paragraphs") }
        .map { |paragraph| paragraph.fetch("name") }
    end

    it "has no occurrences in the extracted covers" do
      expect(names & add_in_styles).to be_empty
    end
  end

  Set2025::TEMPLATES.zip([20, 20, 22, 22, 20, 22]).each do |template, count|
    context "with the #{template.key} cover" do
      let(:paragraphs) do
        cover_layout.fetch("templates").find do |cover|
          cover.fetch("key") == template.key
        end.fetch("paragraphs")
      end

      it "includes every paragraph through the first section break" do
        expect(paragraphs.size).to eq(count)
      end

      it "starts with the classification table" do
        label = template.key == "enterprise" ? "CCS  " : "ICS  "
        expect(paragraphs.first).to eq(
          "id" => "afff9", "name" => "header", "text" => label,
        )
      end

      it "ends with the default-style break paragraph" do
        expect(paragraphs.last.fetch("name")).to eq("Normal")
      end

      def spacer_or_break?(paragraph, index)
        paragraph.fetch("name") == "Normal" &&
          (paragraph.fetch("text").empty? || index == paragraphs.size - 1)
      end

      it "maps paragraphs other than default spacers and the section break" do
        paragraphs.each_with_index do |paragraph, index|
          next if spacer_or_break?(paragraph, index)

          constructs = mapping.fetch("constructs")[paragraph.fetch("name")]
          expect(Array(constructs)).to include(a_string_starting_with("cover/"))
        end
      end
    end
  end

  context "with a section containing a table and a field" do
    let(:document) do
      Moxml.parse(<<~XML)
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
          <w:body>
            <w:tbl><w:tr><w:tc><w:p><w:pPr><w:pStyle w:val="title"/></w:pPr>
              <w:r><w:t>Title </w:t></w:r><w:r><w:t>placeholder</w:t></w:r>
            </w:p></w:tc></w:tr></w:tbl>
            <w:p/>
            <w:p><w:pPr><w:sectPr/></w:pPr>
              <w:r><w:instrText> FORMTEXT </w:instrText></w:r>
              <w:r><w:t>result</w:t></w:r>
            </w:p>
            <w:p><w:r><w:t>Body</w:t></w:r></w:p>
          </w:body>
        </w:document>
      XML
    end
    let(:styles) do
      [
        { "id" => "normal", "name" => "Normal", "type" => "paragraph",
          "default" => true },
        { "id" => "title", "name" => "Cover title", "type" => "paragraph" },
      ]
    end
    let(:expected) do
      [
        { "id" => "title", "name" => "Cover title",
          "text" => "Title placeholder" },
        { "id" => "normal", "name" => "Normal", "text" => "" },
        { "id" => "normal", "name" => "Normal", "text" => "result" },
      ]
    end

    it "keeps cells, spacers and field results through the section break" do
      expect(described_class.paragraphs(document, styles)).to eq(expected)
    end
  end
end
