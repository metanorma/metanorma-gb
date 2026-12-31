# frozen_string_literal: true

require "yaml"
require "metanorma/iso/document"
require "metanorma/iso/docx"
require "metanorma/iso/docx/renderers/base"
require_relative "../../presentation/set2025"

module Metanorma
  module Gb
    module Docx
      module Renderers
        # Apply SET 2025 styles while preserving ISO's label and child layout.
        module LabelledBlockStyles
          DATA_DIR = File.expand_path("../../../../../data/gb", __dir__).freeze
          Anchoring = Metanorma::Iso::Docx::Renderers::Anchoring

          def initialize(template: Presentation::Set2025.template_for, **)
            super(**)
            @constructs = load_data("style_mapping").fetch("constructs")
            inventory = load_data("style_inventory").fetch("templates")
              .find { |entry| entry.fetch("file") == template.file }
            @style_ids = inventory.fetch("styles").filter_map do |style|
              if style.fetch("type") == "paragraph"
                [style.fetch("name"),
                 style.fetch("id")]
              end
            end.to_h
          end

          private

          def with_inline_label(node, doc, _iso_key)
            key = block_construct(node)
            children = block_children(node)
            inline = inline_label_paragraph?(children)
            lead = build_paragraph(style_id(label_construct(key, node)))
            # The presentation label already contains the template numbering.
            lead.numbering(0) if lead.style
            append_lead(node, doc, lead, inline ? children.shift : nil)
            children.each { |child| render_block_child(child, doc, "#{key}/p") }
          end

          def append_lead(node, doc, lead, child)
            append_label(lead, label_text(node), inline: !child.nil?)
            child ? append_first_child(child, lead) : lead.keep_next
            anchor_paragraph(node, lead)
            doc << lead
          end

          def append_first_child(child, lead)
            @inline_renderer.render(child, lead)
            anchor_paragraph(child, lead)
            @context.mark_zone_paragraph
          end

          def render_block_child(child, doc, key)
            return @walker.dispatch(child, doc) unless
              inline_label_paragraph?([child])

            paragraph = Anchoring.first_paragraph_added(doc) do
              @walker.dispatch(child, doc)
            end
            paragraph = paragraph.model if paragraph.respond_to?(:model)
            paragraph.properties.style = style_id(key) if paragraph&.properties
          end

          def block_construct(node)
            numbered = !node.autonum.to_s.empty?
            numbered ? "#{block_kind}[numbered]" : block_kind
          end

          def label_construct(key, _node)
            key
          end

          def style_id(key)
            @constructs.each do |name, constructs|
              next unless Array(constructs).include?(key)
              next unless @style_ids.key?(name)

              return @style_ids[name]
            end
            nil
          end

          def load_data(name)
            YAML.safe_load_file(File.join(DATA_DIR, "#{name}.yml"))
          end
        end

        class NoteRenderer < Metanorma::Iso::Docx::Renderers::NoteRenderer
          include LabelledBlockStyles

          private

          def block_kind
            "note"
          end

          def label_construct(key, node)
            # The typed note does not retain a language attribute. The
            # presentation label distinguishes English from Chinese notes.
            english = label_text(node).to_s.match?(/\A(?:英文注|NOTE\b)/i)
            english ? "#{key}[@language=en]" : key
          end
        end
      end
    end
  end
end
