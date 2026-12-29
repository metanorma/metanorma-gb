# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        class Paragraph < IsoDoc::Iso::Docx::Renderers::ParagraphRenderer
          include Base

          private

          def resolve_paragraph_style(node)
            if node.type_attr == "floating-title"
              return heading_style(attribute_value(node, :depth) || 1)
            end

            @resolver.paragraph_style_or_nil(node.class_attr) if node.class_attr
          end
        end
      end
    end
  end
end
