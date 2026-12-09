# frozen_string_literal: true

require "isodoc/iso/docx"

module IsoDoc
  module Gb
    module Docx
      module Renderers
        class TableRenderer < IsoDoc::Iso::Docx::Renderers::TableRenderer
          private

          def render_table_section(section, table, row_type)
            first_row = table.model.rows.size
            super
            return unless row_type == :header

            table.model.rows.drop(first_row).each do |row|
              row.properties ||= Uniword::Wordprocessingml::TableRowProperties.new
              row.properties.tbl_header =
                Uniword::Wordprocessingml::TableRowProperties.coerce_table_header(true)
            end
          end
        end
      end
    end
  end
end
