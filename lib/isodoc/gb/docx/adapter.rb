# frozen_string_literal: true

require "isodoc/iso/docx"
require "metanorma/gb/document"
require_relative "templates"
require_relative "cover_renderer"
require_relative "numbering"

module IsoDoc
  module Gb
    module Docx
      # Render the GB typed model using the routed SET 2025 template.
      class Adapter < IsoDoc::Iso::Docx::Adapter
        STYLE_MAPPING_CONFIG = File.expand_path(
          "../../../../data/gb/docx/style_mapping.yml", __dir__
        ).freeze

        def initialize(template_path: Templates.template_path,
                       style_mapping_config: STYLE_MAPPING_CONFIG, **)
          # SET 2025 styles must not inherit ISO DIS rendering overrides.
          super(template: :gb, template_path: template_path,
                style_mapping_config: style_mapping_config)
          styles = YAML.safe_load_file(style_mapping_config)
            .fetch("numbering_styles", {})
          @style_mapping.numbering.merge!(
            Numbering.template_ids(template_path, styles),
          )
        end

        private

        def build_top_level_renderers
          super
          @cover_renderer = CoverRenderer.new(
            drafting_explanation_title: @drafting_explanation_title,
          )
        end

        def parse_xml(source)
          xml = if source.is_a?(String) && File.exist?(source)
                  File.read(source, encoding: "utf-8")
                else
                  source.to_s
                end
          # Reuse the localized multipart title composed by presentation XML.
          @drafting_explanation_title = Nokogiri::XML(xml)
            .at_xpath("//*[local-name()='gb-drafting-explanation-title']")&.text
          parse_model_with_ordering(Metanorma::Gb::Document::Root,
                                    flatten_number_stems(xml))
        end
      end
    end
  end
end
