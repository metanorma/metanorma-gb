# frozen_string_literal: true

require_relative "clause"
require_relative "blocks"

module IsoDoc
  module Gb
    module Docx
      module Renderers
        class Terms < IsoDoc::Iso::Docx::Renderers::TermsSectionRenderer
          include ClauseHeading
        end

        class Definitions < IsoDoc::Iso::Docx::Renderers::DefinitionSectionRenderer
          include ClauseHeading
        end

        # TCS has no term styles. Word numbers the term like an untitled
        # clause one level below its section. The rest is body text.
        class Term < IsoDoc::Iso::Docx::Renderers::TermRenderer
          include Base
          include BlockLabel

          # The presentation label is already in the document's language.
          DEPRECATED_LABEL = "被取代："

          private

          def render_term_number(term, doc)
            name = attribute_value(term, :fmt_name)
            return if name.nil? || collect_all_text(name).strip.empty?

            para = term_number_paragraph(@context.section_depth + 1)
            with_bookmark(term, para) { nil }
            doc << para
          end

          def term_number_paragraph(depth)
            para = build_paragraph(heading_style(depth, unnumbered: true))
            num_id = @resolver.heading_num_id(annex: @context.in_annex)
            para.numbering(num_id, depth - 1)
            para
          end

          # Presentation XML writes a designation for each language, even
          # when the author supplied only one.
          def render_designation_paragraphs(designation, *, **)
            super unless blank_designation?(designation)
          end

          def inner_paragraphs(designation)
            super.reject { |para| blank_designation?(para) }
          end

          def blank_designation?(node)
            parts = attribute_collection(node, :p)
            parts = attribute_collection(node, :semx) if parts.empty?
            return collect_all_text(node).strip.empty? if parts.empty?

            parts.all? { |part| blank_designation?(part) }
          end

          def deprecated_prefix(designation)
            DEPRECATED_LABEL if attribute_collection(designation, :p).empty?
          end

          # Body text supplies its own spacing.
          def apply_definition_spacing(*); end

          def render_leading_list(list, doc)
            @walker.dispatch(list, doc)
          end

          def render_term_note(note, doc)
            @context.with_note { with_inline_label(note, doc, :note) }
          end

          # GB labels a term note like any other note.
          def term_note?(_node)
            false
          end

          # The example label comes from the presentation XML.
          def build_paragraph(key)
            para = super
            if key == :example
              para.numbering(0)
              para.indent(**@resolver.label_indent(para.style.value))
            end
            para
          end
        end

        class DefinitionList < IsoDoc::Iso::Docx::Renderers::DefinitionListRenderer
          private

          # As in tables, the TCS renderers handle blocks inside a cell.
          def cell_registry
            @walker
          end

          def term_note_renderer
            @term_note_renderer ||= Note.new(**renderer_options)
          end

          def term_example_renderer
            @term_example_renderer ||= Term.new(**renderer_options)
          end

          def renderer_options
            { resolver: @resolver, context: @context,
              inline_renderer: @inline_renderer, walker: @walker }
          end
        end
      end
    end
  end
end
