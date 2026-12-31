# frozen_string_literal: true

require "moxml"
require "yaml"
require_relative "section_manager"

module Metanorma
  module Gb
    module Docx
      # Describes the parts and section references for a future DOCX adapter.
      class HeaderFooter
        Part = Struct.new(:name, :relationship_type, :content_type, :xml,
                          keyword_init: true)
        REL_BASE = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        CONTENT_BASE = "application/vnd.openxmlformats-officedocument." \
                       "wordprocessingml"
        STYLE_INVENTORY = File.expand_path(
          "../../../../data/gb/style_inventory.yml", __dir__
        )

        def initialize(template_key)
          @sections = template_data(SectionManager::INVENTORY, template_key)
            .fetch("sections")
          styles = template_data(STYLE_INVENTORY, template_key).fetch("styles")
          @styles = styles.select { |style| style.fetch("type") == "paragraph" }
            .to_h { |style| [style.fetch("name"), style.fetch("id")] }
        end

        # Each map is keyed by the Word section reference type.
        def cover
          build_section(@sections.first, %w[first even default], blank: true)
        end

        def body
          build_section(@sections.last, %w[even default], blank: false)
        end

        private

        def template_data(path, key)
          YAML.safe_load_file(path).fetch("templates")
            .find { |entry| entry.fetch("key") == key } ||
            raise(ArgumentError, "Unknown SET 2025 template: #{key.inspect}")
        end

        def build_section(section, types, blank:)
          %w[header footer].to_h do |kind|
            refs = section.fetch("#{kind}s").to_h do |ref|
              [ref.fetch("kind"), ref]
            end
            parts = types.to_h do |type|
              [type, build_part(kind, type, refs, blank: blank)]
            end
            [kind, parts]
          end
        end

        def build_part(kind, type, refs, blank:)
          ref = refs[type]
          section = blank ? "cover" : "body"
          name = ref&.fetch("part") || "word/#{kind}-#{section}-#{type}.xml"
          source = ref || refs["default"]
          instructions = blank ? [] : source.fetch("instructions")
          Part.new(name: name, relationship_type: "#{REL_BASE}/#{kind}",
                   content_type: "#{CONTENT_BASE}.#{kind}+xml",
                   xml: part_xml(kind, style_id(kind, type), instructions))
        end

        def style_id(kind, type)
          position = type == "even" ? "偶数页" : "奇数页"
          role = kind == "header" ? "页眉" : "页脚"
          @styles.fetch("标准文件_#{role}#{position}")
        end

        def part_xml(kind, style, instructions)
          root = kind == "header" ? :hdr : :ftr
          ns = { "xmlns:w" => SectionManager::WORD_NAMESPACE }
          Moxml.new.build do |xml|
            xml.declaration
            xml["w"].public_send(root, ns) do
              xml["w"].p { write_paragraph(xml, style, instructions) }
            end
          end.to_xml
        end

        def write_paragraph(xml, style, instructions)
          xml["w"].pPr { xml["w"].pStyle("w:val" => style) }
          instructions.each do |instruction|
            xml["w"].fldSimple("w:instr" => instruction, "w:dirty" => "true") do
              xml["w"].r { xml["w"].t }
            end
          end
        end
      end
    end
  end
end
