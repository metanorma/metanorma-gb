# frozen_string_literal: true

require "isodoc/iso/docx"
require_relative "../docx"

module IsoDoc
  module Gb
    module Docx
      # A fresh ISO context and inline renderer keep bookmarks and counters
      # local to the Uniword document being rendered.
      class Walker
        def initialize(resolver: StyleResolver.new)
          @resolver = resolver
        end

        def walk(root, doc)
          context = IsoDoc::Iso::Docx::Context.new
          registry = Renderers::Registry.new
          walker = IsoDoc::Iso::Docx::Renderers::Walker.new(registry.method(:dispatch))
          registry.register_body(
            resolver: @resolver, context: context, walker: walker,
            inline_renderer: InlineRenderer.new(context, @resolver, doc)
          )
          registry.dispatch(root, doc)
          doc
        end
      end
    end
  end
end
