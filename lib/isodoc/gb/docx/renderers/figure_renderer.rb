# frozen_string_literal: true

require "yaml"
require "isodoc/iso/docx"
require_relative "../../set2025"

module IsoDoc
  module Gb
    module Docx
      module Renderers
        class FigureRenderer < IsoDoc::Iso::Docx::Renderers::FigureRenderer
          DATA_DIR = File.expand_path("../../../../../data/gb", __dir__).freeze

          def initialize(template: Set2025.template_for, **)
            super(**)
            @constructs = load_data("style_mapping").fetch("constructs")
            @paragraph_styles = paragraph_styles(template)
          end

          private

          def paragraph_styles(template)
            inventory = load_data("style_inventory").fetch("templates")
              .find { |entry| entry.fetch("file") == template.file }
            inventory.fetch("styles").filter_map do |style|
              next unless style.fetch("type") == "paragraph"

              [style.fetch("name"), style.fetch("id")]
            end.to_h
          end

          def load_data(name)
            YAML.safe_load_file(File.join(DATA_DIR, "#{name}.yml"))
          end

          def render_image(figure, doc)
            paragraphs = doc.model.body.paragraphs
            start = paragraphs.size
            super
            key = @context.in_annex ? "annex/figure" : "figure"
            style = construct_style(key)
            paragraphs.drop(start).each do |paragraph|
              paragraph.properties ||= Uniword::Wordprocessingml::ParagraphProperties.new
              paragraph.properties.style = style
            end
          end

          def render_name(figure, doc)
            name = figure_name(figure)
            return unless name

            key = @context.in_annex ? "annex/figure/name" : "figure/name"
            para = build_paragraph(construct_style(key))
            para.numbering(0) if figure.fmt_name || figure.unnumbered
            with_bookmark(figure, para) { @inline_renderer.render(name, para) }
            doc << para
          end

          def render_notes(figure, doc)
            Array(attribute_value(figure, :footnotes)).each do |footnote|
              render_footnote(footnote, doc)
            end
            super
          end

          def render_footnote(footnote, doc)
            style = construct_style("figure/footnote", description: false)
            Array(footnote.p).each_with_index do |body, index|
              para = build_paragraph(index.zero? ? style : description_style)
              @inline_renderer.render(body, para)
              doc << para
            end
          end

          def resolve_style(style_key)
            return description_style if style_key == :figure_note

            super
          end

          def render_key_name(key, doc)
            return unless attribute_value(key, :name)

            para = build_paragraph(description_style)
            para.keep_next
            para << Uniword::Builder::RunBuilder.new.text(collect_text(key.name)).bold
            doc << para
          end

          def description_style
            construct_style("figure/footnote", description: true)
          end

          def construct_style(key, description: false)
            # Both footnote paragraph styles share one construct in the map.
            name = @constructs.find do |style, constructs|
              Array(constructs).include?(key) &&
                @paragraph_styles.key?(style) &&
                style.end_with?("说明") == description
            end&.first
            @paragraph_styles[name]
          end
        end
      end
    end
  end
end
