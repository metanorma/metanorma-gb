# frozen_string_literal: true

require "uniword"
require "metanorma/document"
require "isodoc/iso/docx"

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # Keeps every source header row on subsequent pages of a GB table.
        class TableRenderer < IsoDoc::Iso::Docx::Renderers::TableRenderer
          private

          def render_table_row(table_row, tbl, row_type, spans)
            row = super
            row.header_row if row_type == :header
            row
          end
        end
      end
    end
  end
end
