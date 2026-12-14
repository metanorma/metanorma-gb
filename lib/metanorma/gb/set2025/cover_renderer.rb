# frozen_string_literal: true

require "yaml"

module Metanorma
  module Gb
    module Set2025
      # Writes cover paragraphs into a WordprocessingML builder with w in scope.
      class CoverRenderer
        DATA_DIR = File.expand_path("../../../../data/gb", __dir__).freeze
        DRAFT_SLOTS = %i[english_title conformity draft_category completion
                         patent_notice].freeze

        FIELD_BY_ROLE = {
          "cover/identifier" => "doc_id",
          "cover/title" => "main_title",
        }.freeze

        def initialize(bibdata, router:)
          @fields = Cover::Fields.new(bibdata, language: "zh").to_h
          @router = router
          @constructs = load_data("style_mapping").fetch("constructs")
          @paragraphs = cover_layout.fetch("paragraphs")
        end

        def render(xml)
          draft_slots = DRAFT_SLOTS.each
          @paragraphs.each do |entry|
            name = entry.fetch("name")
            text = paragraph_text(entry, draft_slots)
            write_paragraph(xml, @router.style_id(name), text) unless text.nil?
          end
        end

        private

        def load_data(name)
          YAML.safe_load_file(File.join(DATA_DIR, "#{name}.yml"))
        end

        def cover_layout
          designation = normalize(@router.designation)
          load_data("cover_layout").fetch("templates").find do |layout|
            layout.fetch("paragraphs").any? do |entry|
              roles(entry).include?("cover/kind") &&
                normalize(entry.fetch("text")) == designation
            end
          end || raise(KeyError, "No SET 2025 cover for #{@router.designation}")
        end

        def normalize(text)
          text.gsub(/[[:space:]]+/, "")
        end

        def roles(entry)
          Array(@constructs[entry.fetch("name")])
        end

        def paragraph_text(entry, draft_slots)
          template_text = entry.fetch("text")
          constructs = roles(entry)
          return title_block_text(entry, draft_slots.next) if
            constructs.include?("cover/title[@language=en]")
          return library_text(template_text) if constructs.include?("header")

          single_role_text(constructs.first, template_text)
        end

        def single_role_text(role, template_text)
          if role == "cover/kind"
            return template_text.empty? ? "" : present("standard_class")
          end

          field = FIELD_BY_ROLE[role]
          field ? present(field) : formatted_field(role)
        end

        def formatted_field(role)
          case role
          when "cover/identifier-replaces" then supersedes
          when "cover/date-issued" then labeled_date("published")
          when "cover/date-implemented" then labeled_date("implemented")
          when "cover/issuer" then issuer_line
          else ""
          end
        end

        # The layout uses one paragraph style for five consecutive slots.
        def title_block_text(entry, slot)
          case slot
          when :english_title then present("other_title")
          when :conformity then parenthesize(present("iso_relation"))
          when :draft_category then parenthesize(present("draft_category"))
          when :completion then completion_line
          when :patent_notice then patent_notice(entry)
          end
        end

        def completion_line
          date = present("completion_date")
          parenthesize("#{@fields['completion_label']}#{date}") if date
        end

        def patent_notice(entry)
          return unless present("completion_label")

          options = entry.fetch("dropdowns", []).flat_map do |d|
            d.fetch("options")
          end
          options.find { |option| !option.strip.empty? }
        end

        def parenthesize(text)
          "#{@fields['open_paren']}#{text}#{@fields['close_paren']}" if text
        end

        def library_text(template_text)
          label = template_text[/ICS|CCS/]
          code = label && present(label.downcase)
          return unless code

          template_text.start_with?(label) ? template_text : code
        end

        def present(key)
          value = @fields[key]
          value unless value.to_s.strip.empty?
        end

        def supersedes
          replaced = Array(@fields["supersedes"])
          return if replaced.empty?

          "#{@fields['supersedes_label']} #{replaced.join('、')}"
        end

        def issuer_line
          issuer = present("issuer")
          return if issuer.nil? || issuer.strip == "(not supplied)"

          "#{issuer}　　发布"
        end

        def labeled_date(kind)
          date = present("#{kind}_date")
          "#{date}#{@fields["#{kind}_label"]}" if date
        end

        def write_paragraph(xml, style_id, text)
          xml["w"].p do
            xml["w"].pPr { xml["w"].pStyle("w:val" => style_id) }
            unless text.empty?
              xml["w"].r { xml["w"].t(text, "xml:space" => "preserve") }
            end
          end
        end
      end
    end
  end
end
