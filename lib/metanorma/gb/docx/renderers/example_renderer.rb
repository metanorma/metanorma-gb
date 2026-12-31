# frozen_string_literal: true

require_relative "note_renderer"

module Metanorma
  module Gb
    module Docx
      module Renderers
        class ExampleRenderer < Metanorma::Iso::Docx::Renderers::ExampleRenderer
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
