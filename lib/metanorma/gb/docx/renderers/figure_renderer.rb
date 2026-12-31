# frozen_string_literal: true

require "yaml"
require "metanorma/iso/docx"
require_relative "../../presentation/set2025"

module Metanorma
  module Gb
    module Docx
      module Renderers
        class FigureRenderer < Metanorma::Iso::Docx::Renderers::FigureRenderer
          DATA_DIR = File.expand_path("../../../../../data/gb", __dir__).freeze

          def initialize(template: Presentation::Set2025.template_for, **)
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
            primary, english = Array(figure.name)
            formatted, formatted_english = Array(figure.fmt_name)
            # A subfigure has no unnumbered attribute.
            unnumbered = attribute_value(figure, :unnumbered)
            render_primary_name(formatted || primary, figure, doc,
                                unnumbered: formatted || unnumbered)
            render_english_name(
              formatted_english || english, doc,
              unnumbered: formatted_english || unnumbered
            )
          end

          def render_primary_name(name, figure, doc, unnumbered:)
            return unless name

            key = @context.in_annex ? "annex/figure/name" : "figure/name"
            para = build_paragraph(construct_style(key))
            para.numbering(0) if unnumbered
            with_bookmark(figure, para) { @inline_renderer.render(name, para) }
            doc << para
          end

          # The typed model keeps both names in Chinese-first order,
          # but drops the language attributes.
          def render_english_name(name, doc, unnumbered:)
            return unless name

            style = construct_style("figure/name[@language=en]")
            return unless style

            para = build_paragraph(style)
            para.numbering(0) if unnumbered
            @inline_renderer.render(name, para)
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
