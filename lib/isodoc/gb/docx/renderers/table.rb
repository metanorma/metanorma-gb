# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        module BlockCaption
          private

          def render_caption(block, doc, key,
                             name = block.fmt_name || block.name)
            return unless name

            key = :"annex_#{key}" if @context.in_annex
            para = build_paragraph(key)
            formatted = name.equal?(block.fmt_name)
            if formatted || attribute_value(block, :unnumbered)
              para.numbering(0)
            end
            with_bookmark(block, para) { @inline_renderer.render(name, para) }
            doc << para
          end
        end

        class Table < IsoDoc::Iso::Docx::Renderers::TableRenderer
          include BlockCaption

          CELL_BLOCKS = [
            Metanorma::Document::Components::Lists::OrderedList,
            Metanorma::Document::Components::Lists::UnorderedList,
            Metanorma::Document::Components::Blocks::NoteBlock,
            Metanorma::Document::Components::MultiParagraph::QuoteBlock,
            Metanorma::Document::Components::AncillaryBlocks::ExampleBlock,
            Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
            Metanorma::Document::Components::AncillaryBlocks::FormulaBlock,
            Metanorma::Document::Components::AncillaryBlocks::SourcecodeBlock,
          ].freeze

          private

          def render_table_name(table, doc)
            render_caption(table, doc, :table_title)
          end

          def table_cell_style_key(_row_type)
            :body_text
          end

          # ISO writes the reference letter into the footnote row. Suppress
          # the TCS style's automatic letter, including on continuations.
          def build_paragraph(key)
            para = super
            para.numbering(0) if key == :table_footnote
            para
          end

          # ISO's cell handlers use ISO list numbering and cell text styles.
          # Let the same TCS renderers handle blocks inside a cell.
          def dispatch_cell_element(element, target)
            case element
            when *CELL_BLOCKS
              @walker.dispatch(element, target)
            else
              super
            end
          end
        end

        class Sourcecode < IsoDoc::Iso::Docx::SourcecodeRenderer
          include Base
          include BlockCaption

          def initialize(**)
            super
            # ISO's code renderer calls the inline renderer through @inline.
            @inline = @inline_renderer
          end

          private

          def render_caption(sourcecode, doc)
            super(sourcecode, doc, :figure_title, caption_node(sourcecode))
          end

          # Without a body wrapper, ISO walks the caption alongside the code.
          def block_element?(element)
            inline = Metanorma::Document::Components::Inline
            element.is_a?(inline::NameWithIdElement) ||
              element.is_a?(inline::FmtNameElement) || super
          end
        end

        class Figure < IsoDoc::Iso::Docx::Renderers::FigureRenderer
          include BlockCaption

          private

          def render_name(figure, doc)
            render_caption(figure, doc, :figure_title)
          end

          def render_notes(figure, doc)
            @walker.walk_attribute(figure, :note, doc)
          end
        end
      end
    end
  end
end
