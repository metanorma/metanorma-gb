# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      class BodyRenderer
        include Renderers::Base

        def render(root, doc)
          SectionManager.with_body_style(doc, @resolver.context_body_style) do
            %i[preface sections annex].each do |part|
              @walker.walk_attribute(root, part, doc)
            end
            @context.with_bibliography do
              @walker.walk_attribute(root, :bibliography, doc)
            end
          end
        end
      end
    end
  end
end
