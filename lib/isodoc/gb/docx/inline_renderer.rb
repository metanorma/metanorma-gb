# frozen_string_literal: true

require_relative "renderers/clause"

module IsoDoc
  module Gb
    module Docx
      class InlineRenderer < Renderers::HeadingInlineRenderer
        # ISO places a titleless clause's bookmarks on its first paragraph.
        # Apply the 无 style at that same point, including for split paragraphs.
        def with_unnumbered_clause(style, names, &)
          with_untitled_numbering(style_id: style, num_id: 0, ilvl: 0) do
            with_clause_number(nil, names, &)
          end
        end
      end
    end
  end
end
