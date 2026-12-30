# frozen_string_literal: true

require "isodoc/iso/docx"
require_relative "../docx"
require_relative "toc_builder"

module IsoDoc
  module Gb
    module Docx
      # A fresh ISO context and inline renderer keep bookmarks and counters
      # local to the Uniword document being rendered.
      class Walker
        def initialize(resolver: StyleResolver.new)
          @resolver = resolver
        end

        def walk(root, doc, contents: false)
          context = IsoDoc::Iso::Docx::Context.new
          inline = InlineRenderer.new(context, @resolver, doc)
          if contents
            TocBuilder.new(@resolver, inline, context).render(root, doc)
            doc.page_break
          end
          body_registry(context, inline).dispatch(root, doc)
          doc
        end

        private

        def body_registry(context, inline)
          registry = Renderers::Registry.new
          walker = IsoDoc::Iso::Docx::Renderers::Walker.new(registry.method(:dispatch))
          registry.register_body(
            resolver: @resolver, context: context, walker: walker,
            inline_renderer: inline
          )
          registry
        end
      end
    end
  end
end
