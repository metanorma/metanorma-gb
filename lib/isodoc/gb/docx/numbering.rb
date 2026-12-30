# frozen_string_literal: true

require "yaml"
require "moxml"
require "zip"

module IsoDoc
  module Gb
    module Docx
      # Resolve family-relative levels to the selected template's Word IDs.
      class Numbering
        DATA_DIR = File.expand_path("../../../../data/gb", __dir__).freeze
        DEPTH_STYLES = {
          "chapter" => "标准文件_章标题",
          "intro" => "标准文件_前言、引言标题",
          "annex" => "标准文件_附录标识",
          "annex-en" => "标准文件_附录英文标识",
          "note" => "标准文件_注×：",
          "example" => "标准文件_示例×：",
          "figure-table-footnote" => "标准文件_图表脚注",
        }.merge(
          %w[一 二 三 四 五].each_with_index.with_object({}) do |(name, i), styles|
            styles["clause-#{i + 1}"] = "标准文件_#{name}级条标题"
            styles["untitled-#{i}"] = "#{name}级无标题条"
          end,
        ).freeze
        LIST_STYLES = {
          "dash" => "标准文件_一级项",
          "decimal" => "标准文件_数字编号列项",
          "alpha" => "标准文件_字母编号列项（一级）",
          "roman-upper" => "标准文件_大写罗马数字编号列项",
          "roman-lower" => "标准文件_小写罗马数字编号列项",
          "boxed" => "标准文件_方框数字列项",
          "bullet" => "标准文件_三级项2",
        }.freeze
        STYLE_NAMES = DEPTH_STYLES.merge(LIST_STYLES).freeze

        # Semantic adapter keys use shared styleIds, never shared numIds.
        def self.template_ids(path, style_ids)
          return {} if style_ids.empty?

          xml = template_xml(path, "styles")
          styles = xml.xpath("//w:style").to_h do |style|
            [style.at_xpath("@w:styleId").value, style]
          end
          style_ids.to_h do |key, id|
            [key.to_sym, style_num_id(styles, id)]
          end
        end

        def self.style_num_id(styles, id, visited = [])
          if visited.include?(id)
            raise ArgumentError, "Circular numbering style inheritance: #{id}"
          end

          style = styles.fetch(id)
          num_id = style.at_xpath("w:pPr/w:numPr/w:numId/@w:val")
          return Integer(num_id.value) if num_id

          parent = style.at_xpath("w:basedOn/@w:val") ||
            raise(ArgumentError, "No numbering for SET 2025 style #{id}")

          style_num_id(styles, parent.value, visited + [id])
        end
        private_class_method :style_num_id

        def self.template_xml(path, part)
          Zip::File.open(path) do |zip|
            Moxml.new.parse(zip.read("word/#{part}.xml"), strict: false)
          end
        end
        private_class_method :template_xml

        # Literal labels cancel Word numbering, including its paragraph indent.
        # Resolve numId through abstractNumId before looking up the level.
        def self.template_indents(path)
          xml = template_xml(path, "numbering")
          definitions = xml.xpath("//w:abstractNum").to_h do |definition|
            [definition.at_xpath("@w:abstractNumId").value,
             level_indents(definition)]
          end
          xml.xpath("//w:num").to_h do |num|
            id = num.at_xpath("w:abstractNumId/@w:val").value
            [Integer(num.at_xpath("@w:numId").value), definitions.fetch(id)]
          end
        end

        def self.level_indents(definition)
          definition.xpath("w:lvl").to_h do |level|
            # Uniword writes the left-to-right equivalent of w:start.
            values = {
              left: level.at_xpath("w:pPr/w:ind/@w:start")&.value,
              hanging: level.at_xpath("w:pPr/w:ind/@w:hanging")&.value,
              first_line: level.at_xpath("w:pPr/w:ind/@w:firstLine")&.value,
            }
            [Integer(level.at_xpath("@w:ilvl").value),
             values.compact.transform_values(&:to_i)]
          end
        end
        private_class_method :level_indents

        def initialize(template: "national")
          @styles = inventory("style_inventory", template).fetch("styles")
          @styles_by_id = @styles.to_h { |style| [style.fetch("id"), style] }
          @numbering = inventory("numbering", template)
        end

        # level is a zero-based index within the family. Depth keys use 0.
        def resolve(family, level: 0)
          family = family.to_s
          style = family_style(family)
          num = numbering_instance(style)
          levels = family_levels(family, definition_levels(num), style)
          validate_level(family, levels, level)
          result(num, levels.fetch(level), style, family)
        end

        private

        def family_style(family)
          name = STYLE_NAMES.fetch(family) do
            raise ArgumentError,
                  "Unknown SET 2025 numbering family #{family.inspect}"
          end
          @styles.find { |entry| entry.fetch("name") == name }
        end

        def definition_levels(num)
          @numbering.fetch("abstract_nums").find do |entry|
            entry.fetch("id") == num.fetch("abstract_num_id")
          end.fetch("levels")
        end

        def validate_level(family, levels, level)
          return if level.is_a?(Integer) && level >= 0 && levels[level]

          raise ArgumentError,
                "Level #{level.inspect} for #{family.inspect} " \
                "is beyond what the template defines"
        end

        def inventory(file, template)
          templates = YAML.safe_load_file(File.join(DATA_DIR, "#{file}.yml"))
            .fetch("templates")
          templates.find { |entry| entry.fetch("key") == template.to_s } ||
            raise(ArgumentError,
                  "Unknown SET 2025 template #{template.inspect}")
        end

        def numbering_instance(style)
          source = style
          until source["num_id"]
            source = @styles_by_id.fetch(source.fetch("based_on"))
          end
          @numbering.fetch("nums").find do |num|
            num.fetch("id") == source.fetch("num_id")
          end
        end

        def family_levels(family, levels, style)
          if LIST_STYLES.key?(family)
            return levels.select { |entry| entry["p_style"] }
                .sort_by { |entry| entry.fetch("ilvl").to_i }
          end

          [depth_level(levels, style)]
        end

        def depth_level(levels, style)
          levels.find { |entry| entry["p_style"] == style.fetch("id") } ||
            levels.find do |entry|
              entry.fetch("ilvl") == style.fetch("ilvl", "0")
            end
        end

        def result(num, entry, style, family)
          if LIST_STYLES.key?(family)
            style = @styles_by_id.fetch(entry.fetch("p_style"))
          end
          {
            num_id: num.fetch("id"),
            abstract_num_id: num.fetch("abstract_num_id"),
            ilvl: entry.fetch("ilvl"), text: entry.fetch("text"),
            format: entry.fetch("format"), style_id: style.fetch("id"),
            style_name: style.fetch("name")
          }.transform_values(&:dup)
        end
      end
    end
  end
end
