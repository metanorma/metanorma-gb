# frozen_string_literal: true

require_relative "renderers/clause"

module IsoDoc
  module Gb
    module Docx
      class InlineRenderer < Renderers::HeadingInlineRenderer
        # Let Word supply the number on the first body paragraph while ISO
        # keeps the clause bookmarks, including for split paragraphs.
        def with_untitled_clause(numbering, names, &)
          with_untitled_numbering(numbering) do
            with_clause_number(nil, names, &)
          end
        end

        private

        # A bare number and tab can stand in for the caption spans. Drop
        # them only when Word supplies the number, leaving the TOC intact.
        def render_heading_ordered(node, para)
          number, tab = node.element_order
          return super unless tab&.name == "tab" && number.text? &&
            number.text_content.match?(/\A\d+(?:\.\d+)*\z/)

          title = node.dup
          title.element_order = node.element_order.drop(2)
          super(title, para)
        end
      end
    end
  end
end
