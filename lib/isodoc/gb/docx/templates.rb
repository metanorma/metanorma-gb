# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Templates
        NATIONAL = File.expand_path("../../../../data/gb/docx/golden.docx",
                                    __dir__).freeze
        PATHS = { "national" => NATIONAL }.freeze

        def self.template_path(scope = "national")
          PATHS.fetch(scope.to_s, NATIONAL)
        end
      end
    end
  end
end
