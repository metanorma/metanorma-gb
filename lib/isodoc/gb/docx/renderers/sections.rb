# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # Keep top-level paragraphs and clauses in the same mixed-content
        # walk as nested blocks.
        class Sections
          include Base

          def render(sections, doc)
            @walker.walk(sections, doc)
          end
        end
      end
    end
  end
end
