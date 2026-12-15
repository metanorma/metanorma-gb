# frozen_string_literal: true

require "isodoc/iso/docx"
require "metanorma/gb/document"
require_relative "templates"
require_relative "cover_renderer"
require_relative "renderers/clause"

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
          @inline_renderer = Renderers::HeadingInlineRenderer.new(
            @context, @resolver, doc
          )
        end

        def register_section_renderers(registry)
          super
          registry.register(
            Metanorma::Iso::Document::Sections::IsoClauseSection,
            new_renderer(Renderers::ClauseRenderer,
                         share_chapter_counter: true),
          )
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
