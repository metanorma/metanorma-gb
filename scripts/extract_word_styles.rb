# frozen_string_literal: true

# Extracts the Word style inventory, numbering and cover layout of the six
# SET 2025 templates under reference-docs/gb-set2025/templates/ into
#
#   data/gb/style_inventory.yml   one entry per w:style of word/styles.xml
#   data/gb/numbering.yml         the w:abstractNum and w:num of word/numbering.xml
#
#   data/gb/cover_layout.yml      ordered paragraphs of the first section
#
#   bundle exec ruby scripts/extract_word_styles.rb          # rewrite all files
#   bundle exec ruby scripts/extract_word_styles.rb --check  # exit 1 on drift
#
# spec/data/gb/style_inventory_spec.rb re-runs the extraction against the
# committed binaries, so a template revision cannot pass unnoticed.
#
# Dependencies, both already resolved in the repository bundle (moxml is
# pinned in the Gemfile; rubyzip comes with uniword). Never add them to the
# gemspec for this script.

require "digest"
require "fileutils"
require "stringio"
require "yaml"
require "zip"
require "moxml"
require_relative "../lib/isodoc/gb/set2025"

# The Word style and numbering profile of the SAC SET 2025 template set.
module Set2025
  ROOT = File.expand_path("..", __dir__)
  TEMPLATES_DIR = File.join(ROOT, "reference-docs", "gb-set2025", "templates")
  DATA_DIR = File.join(ROOT, "data", "gb")
  INVENTORY_PATH = File.join(DATA_DIR, "style_inventory.yml")
  NUMBERING_PATH = File.join(DATA_DIR, "numbering.yml")
  COVER_LAYOUT_PATH = File.join(DATA_DIR, "cover_layout.yml")
  MAPPING_PATH = File.join(DATA_DIR, "style_mapping.yml")

  TEMPLATES = IsoDoc::Gb::Set2025::TEMPLATES

  STYLES_PART = "word/styles.xml"
  NUMBERING_PART = "word/numbering.xml"
  STYLE_TYPES = %w[paragraph character table numbering].freeze
  ON = %w[1 true on].freeze

  # WordprocessingML access through Moxml.
  module Xml
    module_function

    def part(path, member)
      xml = Zip::File.open(path) { |zip| zip.get_input_stream(member).read }
      Moxml.parse(xml.force_encoding(Encoding::UTF_8))
    end

    def attr(node, name)
      node&.attribute(name)&.value
    end

    # The w:val of a child element, e.g. child(style, "w:name").
    def child(node, path)
      attr(node&.at_xpath(path), "w:val")
    end

    def on?(node, name)
      ON.include?(attr(node, name))
    end

    def each_with(node, xpath)
      node.xpath(xpath).map { |child| yield child }
    end
  end

  # w:style records: identity, the basedOn/next/link relations and numPr.
  module Styles
    module_function

    def entries(document)
      Xml.each_with(document.root, "w:style") { |style| entry(style) }
    end

    def entry(style)
      {
        "id" => Xml.attr(style, "w:styleId"),
        "name" => Xml.child(style, "w:name"),
        "type" => Xml.attr(style, "w:type"),
      }.merge(flags(style), relations(style), num_pr(style), outline(style))
        .compact
    end

    def flags(style)
      {
        "default" => Xml.on?(style, "w:default") || nil,
        "custom_style" => Xml.on?(style, "w:customStyle") || nil,
      }
    end

    def relations(style)
      {
        "based_on" => Xml.child(style, "w:basedOn"),
        "next_style" => Xml.child(style, "w:next"),
        "linked_style" => Xml.child(style, "w:link"),
      }
    end

    # numPr is the numbering a paragraph style carries: numId plus an ilvl.
    def num_pr(style)
      num = style.at_xpath("w:pPr/w:numPr")
      return {} unless num

      {
        "num_id" => Xml.child(num, "w:numId"),
        "ilvl" => Xml.child(num, "w:ilvl"),
      }
    end

    def outline(style)
      { "outline_level" => Xml.child(style, "w:pPr/w:outlineLvl") }
    end
  end

  # w:abstractNum and w:num records.
  module Numbering
    LEVEL_FIELDS = {
      "start" => "w:start",
      "format" => "w:numFmt",
      "text" => "w:lvlText",
      "alignment" => "w:lvlJc",
      "p_style" => "w:pStyle",
      "suffix" => "w:suff",
      "is_legal" => "w:isLgl",
      "restart" => "w:lvlRestart",
    }.freeze

    module_function

    def definitions(document)
      {
        "abstract_nums" => Xml.each_with(document.root, "w:abstractNum") { |num| abstract_num(num) },
        "nums" => Xml.each_with(document.root, "w:num") { |num| num_entry(num) },
      }
    end

    def abstract_num(num)
      {
        "id" => Xml.attr(num, "w:abstractNumId"),
        "multi_level_type" => Xml.child(num, "w:multiLevelType"),
        "levels" => Xml.each_with(num, "w:lvl") { |lvl| level(lvl) },
      }.compact
    end

    def level(lvl)
      { "ilvl" => Xml.attr(lvl, "w:ilvl") }
        .merge(LEVEL_FIELDS.to_h { |key, path| [key, Xml.child(lvl, path)] }.compact)
    end

    def num_entry(num)
      {
        "id" => Xml.attr(num, "w:numId"),
        "abstract_num_id" => Xml.child(num, "w:abstractNumId"),
        "level_overrides" => Xml.each_with(num, "w:lvlOverride") { |o| override(o) },
      }.compact.reject { |_key, value| value.is_a?(Array) && value.empty? }
    end

    def override(lvl)
      {
        "ilvl" => Xml.attr(lvl, "w:ilvl"),
        "start_override" => Xml.child(lvl, "w:startOverride"),
      }.compact
    end
  end

  module Inventory
    HEADER = <<~TEXT
      # Generated by scripts/extract_word_styles.rb from the six SET 2025 templates
      # under reference-docs/gb-set2025/templates/ (SAC "Standard Editor for WORD &
      # WPS" V2.3.22.25, taken unchanged from the installer). Do not edit by hand:
      #   bundle exec ruby scripts/extract_word_styles.rb
      #
      # One entry per w:style of word/styles.xml, in document order. sha256 pins
      # the golden bytes of each template. data/gb/style_mapping.yml maps every
      # style name below to a metanorma construct and is partitioned against
      # this inventory by spec/data/gb/style_inventory_spec.rb.
    TEXT

    module_function

    def build(templates_dir = TEMPLATES_DIR)
      TEMPLATES.map { |template| template_entry(template, templates_dir) }
    end

    # The complete page, as written to style_inventory.yml and read by the spec.
    def page(templates_dir = TEMPLATES_DIR)
      { "templates" => build(templates_dir) }
    end

    def style_of(template, id)
      template["styles"].find { |style| style["id"] == id }
    end

    # A style's numPr: its own, else the one inherited through its basedOn
    # chain (WordprocessingML style inheritance).
    def num_pr(template, style)
      return {} unless style

      own = style.slice("num_id", "ilvl").compact
      return own if own["num_id"]

      num_pr(template, style_of(template, style["based_on"]))
    end

    def template_entry(template, templates_dir)
      path = File.join(templates_dir, template.file)
      styles = Styles.entries(Xml.part(path, STYLES_PART))
      header(template, path).merge("style_counts" => counts(styles), "styles" => styles)
    end

    def header(template, path)
      {
        "key" => template.key,
        "file" => template.file,
        "gbscope" => template.gbscope,
        "prefix" => template.prefix,
        "sha256" => Digest::SHA256.file(path).hexdigest,
      }
    end

    def counts(styles)
      tally = styles.group_by { |style| style["type"] }
      STYLE_TYPES.to_h { |type| [type, tally.fetch(type, []).size] }
    end
  end

  module NumberingFile
    HEADER = <<~TEXT
      # Generated by scripts/extract_word_styles.rb from the six SET 2025 templates
      # under reference-docs/gb-set2025/templates/. Do not edit by hand:
      #   bundle exec ruby scripts/extract_word_styles.rb
      #
      # The w:abstractNum and w:num definitions of each template's word/numbering.xml.
      # A style's num_id (data/gb/style_inventory.yml) resolves to a num here, whose
      # abstract_num_id names the level definitions. p_style is the style a level is
      # bound to; text is the level's lvlText (%1 is the level's own number).
    TEXT

    module_function

    def build(templates_dir = TEMPLATES_DIR)
      TEMPLATES.map do |template|
        path = File.join(templates_dir, template.file)
        { "key" => template.key, "file" => template.file }
          .merge(Numbering.definitions(Xml.part(path, NUMBERING_PART)))
      end
    end

    # The complete page, as written to numbering.yml and read back by the spec.
    def page(templates_dir = TEMPLATES_DIR)
      { "templates" => build(templates_dir) }
    end

    # The level definition a paragraph style resolves to in one template's
    # numbering; num_id "0" is WordprocessingML's "no numbering". A level bound
    # to the style (w:pStyle) wins over the numPr's ilvl.
    def level_definition(template, num_id, ilvl = "0", style_id: nil)
      return nil unless num_id && num_id != "0"

      num = template["nums"].find { |candidate| candidate["id"] == num_id }
      levels = abstract_num(template, num && num["abstract_num_id"])&.fetch("levels", nil)
      return nil unless levels

      levels.find { |level| level["p_style"] == style_id } ||
        levels.find { |level| level["ilvl"] == ilvl }
    end

    def abstract_num(template, id)
      return nil unless id

      template["abstract_nums"].find { |candidate| candidate["id"] == id }
    end
  end

  module CoverLayout
    TEXT_NODES = ".//w:t | .//w:fldChar"

    HEADER = <<~TEXT
      # Generated by scripts/extract_word_styles.rb from the six SET 2025 templates
      # under reference-docs/gb-set2025/templates/. Do not edit by hand:
      #   bundle exec ruby scripts/extract_word_styles.rb
      #
      # Paragraphs in XML document order, including table cells and empty spacers,
      # through the paragraph carrying the first section break (inclusive).
      # id resolves an omitted pStyle to the default paragraph style; name comes
      # from styles.xml. text joins w:t runs, substituting a text field's default
      # when its result is blank. Other whitespace is preserved. dropdowns
      # records legacy dropdown options and result/default indices.
    TEXT

    module_function

    def page(templates_dir = TEMPLATES_DIR)
      { "templates" => TEMPLATES.map do |template|
        template_entry(template, templates_dir)
      end }
    end

    def template_entry(template, templates_dir)
      path = File.join(templates_dir, template.file)
      styles = Styles.entries(Xml.part(path, STYLES_PART))
      document = Xml.part(path, "word/document.xml")
      { "key" => template.key, "file" => template.file,
        "paragraphs" => paragraphs(document, styles) }
    end

    def paragraphs(document, styles)
      default = styles.find do |style|
        style["type"] == "paragraph" && style["default"]
      end
      by_id = styles.to_h { |style| [style["id"], style] }
      records = []
      document.xpath("//w:body/descendant::w:p").each do |paragraph|
        records << entry(paragraph, by_id, default)
        break if paragraph.at_xpath("w:pPr/w:sectPr")
      end
      records
    end

    def entry(paragraph, by_id, default)
      id = Xml.child(paragraph, "w:pPr/w:pStyle") || default.fetch("id")
      record = { "id" => id, "name" => by_id.fetch(id).fetch("name"),
                 "text" => paragraph_text(paragraph) }
      lists = paragraph.xpath("descendant::w:ffData/w:ddList")
      dropdowns = lists.map { |list| dropdown(list) }
      record["dropdowns"] = dropdowns unless dropdowns.empty?
      record
    end

    def paragraph_text(paragraph)
      fields = []
      paragraph.xpath(TEXT_NODES).each_with_object(+"") do |node, text|
        case Xml.attr(node, "w:fldCharType")
        when "begin"
          default = Xml.child(node, "w:ffData/w:textInput/w:default")
          fields << [text.length, default]
        when "end" then replace_blank_result(text, fields.pop)
        when nil then text << node.text
        end
      end
    end

    def replace_blank_result(text, field)
      start, default = field
      return unless default && text[start..].match?(/\A[[:space:]]*\z/)

      text[start..] = default
    end

    def dropdown(list)
      options = Xml.each_with(list, "w:listEntry") do |option|
        Xml.attr(option, "w:val")
      end
      { "options" => options, "result" => Xml.child(list, "w:result"),
        "default" => Xml.child(list, "w:default") }.compact
    end
  end

  # YAML with one line per record for the named collections.
  module Yaml
    FLOW_COLLECTIONS = %w[styles levels nums level_overrides style_counts
                          paragraphs].freeze

    module_function

    def render(data, header)
      stream = Psych.parse_stream(Psych.dump(data))
      flow!(stream, FLOW_COLLECTIONS)
      io = StringIO.new
      Psych::Visitors::Emitter.new(io, line_width: -1).accept(stream)
      "#{header}#{io.string}"
    end

    # Stream and Document only lead to the mappings that carry the collections.
    def flow!(node, keys)
      case node
      when Psych::Nodes::Mapping
        mark_collections!(node, keys)
        node.children.each { |child| flow!(child, keys) }
      when Psych::Nodes::Sequence, Psych::Nodes::Document, Psych::Nodes::Stream
        node.children.each { |child| flow!(child, keys) }
      end
    end

    def mark_collections!(mapping, keys)
      mapping.children.each_slice(2) do |key, value|
        flow_records!(value) if keys.include?(key.value)
      end
    end

    def flow_records!(value)
      case value
      when Psych::Nodes::Mapping
        value.style = Psych::Nodes::Mapping::FLOW
      when Psych::Nodes::Sequence
        value.children.each do |record|
          record.style = Psych::Nodes::Mapping::FLOW if record.is_a?(Psych::Nodes::Mapping)
        end
      end
    end
  end

  # The hand-maintained data/gb/style_mapping.yml: its MECE partition of the
  # inventory and its construct vocabulary.
  module Mapping
    BUCKETS = %w[constructs not_emitted todo].freeze

    module_function

    def load(path = MAPPING_PATH)
      YAML.load_file(path)
    end

    # Every [style name, bucket] pair the mapping lists.
    def entries(mapping)
      BUCKETS.flat_map do |bucket|
        mapping[bucket].keys.map { |name| [name, bucket] }
      end
    end

    def used_constructs(mapping)
      mapping["constructs"].values.flat_map { |value| Array(value) }
    end

    # A vocabulary key with [N] stands for every depth.
    def known?(construct, vocabulary)
      vocabulary.any? { |pattern| matches?(construct, pattern) }
    end

    def matches?(construct, pattern)
      prefix, suffix = pattern.split("[N]", 2)
      return construct == pattern unless suffix

      middle = construct.delete_prefix(prefix).delete_suffix(suffix)
      middle.match?(/\A\[\d+\]\z/)
    end
  end

  module Cli
    USAGE = "Usage: bundle exec ruby scripts/extract_word_styles.rb [--check]".freeze

    module_function

    def run(argv, templates_dir = TEMPLATES_DIR)
      return warn(USAGE) unless argv.empty? || argv == ["--check"]

      outputs = files(templates_dir)
      argv == ["--check"] ? check(outputs) : write(outputs)
    end

    def files(templates_dir)
      [inventory(templates_dir), numbering(templates_dir),
       cover_layout(templates_dir)].to_h
    end

    def inventory(templates_dir)
      [INVENTORY_PATH, page(Inventory.page(templates_dir), Inventory::HEADER)]
    end

    def numbering(templates_dir)
      path, header = NUMBERING_PATH, NumberingFile::HEADER
      [path, page(NumberingFile.page(templates_dir), header)]
    end

    def cover_layout(templates_dir)
      [COVER_LAYOUT_PATH, page(CoverLayout.page(templates_dir), CoverLayout::HEADER)]
    end

    def page(data, header)
      Yaml.render(data, header)
    end

    def check(outputs)
      drifted = outputs.reject do |path, fresh|
        File.exist?(path) && File.read(path, encoding: "UTF-8") == fresh
      end
      return true if drifted.empty?

      warn "Out of date, run scripts/extract_word_styles.rb: #{drifted.keys.join(", ")}"
      false
    end

    def write(outputs)
      outputs.each do |path, content|
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, content, encoding: "UTF-8")
        warn "Wrote #{path.sub("#{ROOT}/", "")}"
      end
      true
    end
  end
end

exit(Set2025::Cli.run(ARGV)) if __FILE__ == $PROGRAM_NAME
