# frozen_string_literal: true

require "uniword"
require "metanorma/document"
require "isodoc/iso/docx"
require "yaml"
require_relative "../../set2025"
require_relative "captions"

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # SET 2025 styles with ISO table layout and repeating header rows.
        class TableRenderer < IsoDoc::Iso::Docx::Renderers::TableRenderer
          include Captions

          DATA_DIR = File.expand_path("../../../../../data/gb", __dir__).freeze

          def initialize(template: Set2025.template_for,
                         caption_languages: {}, formatted_captions: {}, **)
            super(**)
            @caption_languages = caption_languages || {}
            @formatted_captions = formatted_captions || {}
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

          def construct_style(key, description: false)
            name = @constructs.find do |style, constructs|
              Array(constructs).include?(key) &&
                @paragraph_styles.key?(style) &&
                style.end_with?("说明") == description
            end&.first
            @paragraph_styles[name]
          end

          def render_table_name(table, doc)
            render_captions(table, doc, "table/name")
          end

          def render_table_row(table_row, tbl, row_type, spans)
            row = super
            row.header_row if row_type == :header
            row
          end

          def render_cell_content(cell, cell_builder, row_type)
            super
            key = table_cell_style_key(row_type)
            iso_style = @resolver.paragraph_style(key)
            # Keep distinct styles on notes/lists and nested tables intact.
            cell_builder.model.paragraphs.each do |paragraph|
              next unless paragraph.style == iso_style

              paragraph.properties ||= Uniword::Wordprocessingml::ParagraphProperties.new
              paragraph.properties.style = construct_style("table//p")
            end
          end

          def append_table_footnote(cell, label, paragraphs, _style_key)
            paragraphs.each_with_index do |part, index|
              para = build_paragraph(
                construct_style("table/footnote", description: index.positive?),
              )
              if index.zero?
                append_label(para, label)
              end
              @inline_renderer.render(part, para)
              cell << para
            end
          end

          def append_label(para, label)
            append_footnote_label(para, label)
            para << " "
          end
        end
      end
    end
  end
end
