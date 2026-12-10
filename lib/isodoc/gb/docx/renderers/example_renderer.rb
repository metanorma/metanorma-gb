# frozen_string_literal: true

require_relative "note_renderer"

module IsoDoc
  module Gb
    module Docx
      module Renderers
        class ExampleRenderer < IsoDoc::Iso::Docx::Renderers::ExampleRenderer
          include LabelledBlockStyles

          private

          def block_kind
            "example"
          end
        end
      end
    end
  end
end
