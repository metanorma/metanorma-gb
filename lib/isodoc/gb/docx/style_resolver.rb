# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      # Resolve semantic keys to Word style IDs in the TCS template.
      class StyleResolver
        attr_reader :mapping

        def initialize(mapping_data = StyleMapping.load_mapping)
          @mapping = mapping_data
          styles = mapping.fetch("paragraph_styles")
          @numbered_headings = styles.filter_map do |key, id|
            id if key == "annex" || key.start_with?("clause_h", "annex_h")
          end
        end

        def paragraph_style(key)
          mapping.fetch("paragraph_styles").fetch(key.to_s) do
            raise Errors::UnknownStyleError,
                  "no paragraph_style mapping for #{key.inspect}"
          end
        end

        def lookup(key)
          paragraph_style_or_nil(key) || character_style(key)
        end

        def paragraph_style_or_nil(key)
          mapping.fetch("paragraph_styles")[key.to_s]
        end

        def character_style(key)
          mapping.fetch("character_styles")[key.to_s]
        end
        alias span_class_style character_style

        def context_body_style
          paragraph_style(:body_text)
        end

        def image_paragraph_style(_width)
          context_body_style
        end

        def list_num_id(key)
          label_num_ids.fetch(paragraph_style(key))
        end

        def label_indent(style_id, level = 0)
          @indents ||= Numbering.template_indents(StyleMapping.template_path)
          @indents.fetch(label_num_ids.fetch(style_id)).fetch(level)
        end

        def heading_style(depth, annex: false, unnumbered: false)
          level = depth.to_i.clamp(1, 6)
          family = annex ? "annex" : "clause"
          key = "#{family}_h#{level}"
          key += "_untitled" if unnumbered && level > 1
          paragraph_style(key)
        end

        def heading_num_id(annex: false)
          @heading_num_ids ||= Numbering.template_ids(
            StyleMapping.template_path, body: paragraph_style(:clause_h1),
                                        annex: paragraph_style(:annex)
          )
          @heading_num_ids.fetch(annex ? :annex : :body)
        end

        # ISO suppresses presentation labels when Word supplies the number.
        def auto_numbered_style?(id)
          @numbered_headings.include?(id)
        end

        private

        def label_num_ids
          @label_num_ids ||= Numbering.template_ids(
            StyleMapping.template_path,
            mapping.fetch("paragraph_styles").slice(
              "list_dash", "list_alpha", "list_decimal", "list_numbered",
              "annex_list_alpha", "annex_list_decimal",
              "note", "note_numbered", "example", "example_numbered"
            ),
          ).transform_keys { |key| paragraph_style(key) }
        end
      end
    end
  end
end
