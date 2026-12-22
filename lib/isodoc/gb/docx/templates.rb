# frozen_string_literal: true

require_relative "../set2025"

module IsoDoc
  module Gb
    module Docx
      module Templates
        NATIONAL = File.expand_path("../../../../data/gb/docx/golden.docx",
                                    __dir__).freeze

        def self.template_path(gbscope = nil, gbmandate = nil)
          template = Set2025.template_for(gbscope, gbmandate)
          return NATIONAL if template.key == "national"

          File.join(Set2025::TEMPLATES_DIR, template.file)
        end
      end
    end
  end
end
