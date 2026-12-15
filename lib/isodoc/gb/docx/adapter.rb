# frozen_string_literal: true

require "isodoc/iso/docx"
require "metanorma/gb/document"
require_relative "templates"
require_relative "cover_renderer"
require_relative "renderers/list"

module IsoDoc
  module Gb
    module Docx
      # Render the GB typed model using the national SET 2025 template.
      class Adapter < IsoDoc::Iso::Docx::Adapter
        STYLE_MAPPING_CONFIG = File.expand_path(
          "../../../../data/gb/docx/style_mapping.yml", __dir__
        ).freeze

        def initialize(template_path: Templates.template_path,
                       style_mapping_config: STYLE_MAPPING_CONFIG, **)
          # SET 2025 styles must not inherit ISO DIS rendering overrides.
          super(template: :gb, template_path: template_path,
                style_mapping_config: style_mapping_config)
        end

        private

        def build_core_state(doc)
          super
          @list_document = doc
        end

        def register_block_renderers(registry)
          super
          renderer = new_renderer(Renderers::ListRenderer,
                                  document: @list_document)
          lists = Metanorma::Document::Components::Lists
          registry.register(lists::OrderedList, renderer)
          registry.register(lists::UnorderedList, renderer)
        end

        def build_top_level_renderers
          super
          @cover_renderer = CoverRenderer.new
        end

        def parse_xml(source)
          xml = if source.is_a?(String) && File.exist?(source)
                  File.read(source, encoding: "utf-8")
                else
                  source.to_s
                end
          parse_model_with_ordering(Metanorma::Gb::Document::Root,
                                    flatten_number_stems(xml))
        end
      end
    end
  end
end
