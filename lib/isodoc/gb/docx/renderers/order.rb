# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # Every TCS list style inherits level zero. Select the matching
        # numbering level explicitly, including for mixed nested lists.
        module ListLevels
          def render(list, doc)
            key, num_id, level = list_properties
            Array(list.listitem).each do |item|
              para = build_paragraph(key)
              apply_marker(item, para, num_id, level)
              render_item_content(item, doc, para)
            end
            render_attached_notes(list, doc)
          end

          private

          def list_properties
            styles = list_styles
            level = [list_level, styles.size - 1].min
            [styles.fetch(level), @resolver.list_num_id(styles.first), level]
          end

          def apply_marker(_item, para, num_id, level)
            para.numbering(num_id, level)
          end
        end

        class OrderedList < IsoDoc::Iso::Docx::Renderers::OrderedListRenderer
          include ListLevels

          private

          def list_styles
            return %i[annex_list_alpha annex_list_decimal] if @context.in_annex

            %i[list_alpha list_decimal list_numbered]
          end

          def apply_marker(item, para, num_id, level)
            return super if collect_all_text(item.fmt_name).strip.empty?

            para.numbering(0)
            para.indent(**@resolver.label_indent(para.style.value, level))
            append_label(item, para, nil)
          end
        end

        class UnorderedList < IsoDoc::Iso::Docx::Renderers::UnorderedListRenderer
          include ListLevels

          private

          def list_styles
            %i[list_dash list_bullet list_diamond]
          end
        end
      end
    end
  end
end
