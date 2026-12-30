# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        class Paragraph < IsoDoc::Iso::Docx::Renderers::ParagraphRenderer
          include Base

          private

          def apply_style(para, node)
            super
            para.numbering(0) if node.type_attr == "floating-title"
          end

          def resolve_paragraph_style(node)
            if node.type_attr == "floating-title"
              return heading_style(attribute_value(node, :depth) || 1)
            end

            explicit = @resolver.paragraph_style_or_nil(node.class_attr)
            return explicit if explicit

            # The example renderer styles the label and any inline lead itself.
            if @context.zone == :example
              @resolver.paragraph_style(:example_content)
            end
          end
        end
      end
    end
  end
end
