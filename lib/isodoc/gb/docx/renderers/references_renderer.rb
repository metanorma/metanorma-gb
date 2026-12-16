# frozen_string_literal: true

require "isodoc/iso/docx"

module IsoDoc
  module Gb
    module Docx
      module Renderers
        class ReferencesRenderer < IsoDoc::Iso::Docx::Renderers::ReferencesRenderer
          private

          def render_intro(section, doc)
            return unless section.class.attributes.key?(:p)

            Array(section.p).each do |paragraph|
              para = build_paragraph(:body_text)
              @inline_renderer.render(paragraph, para)
              doc << para
            end
          end
        end
      end
    end
  end
end
