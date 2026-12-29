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
      end
    end
  end
end
