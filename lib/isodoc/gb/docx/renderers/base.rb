# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        module Base
          include IsoDoc::Iso::Docx::Renderers::Base

          def heading_style(depth, unnumbered: false)
            # The annex label occupies depth one, before the first chapter.
            depth -= 1 if @context.in_annex
            @resolver.heading_style(depth, annex: @context.in_annex,
                                           unnumbered: unnumbered)
          end
        end
      end
    end
  end
end
