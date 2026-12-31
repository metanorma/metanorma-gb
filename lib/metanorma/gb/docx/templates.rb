# frozen_string_literal: true

require_relative "../presentation/set2025"

module Metanorma
  module Gb
    module Docx
      module Templates
        NATIONAL = File.expand_path("../../../../data/gb/docx/golden.docx",
                                    __dir__).freeze

        def self.template_path(gbscope = nil, gbmandate = nil)
          template = Presentation::Set2025.template_for(gbscope, gbmandate)
          return NATIONAL if template.key == "national"

          File.join(Presentation::Set2025::TEMPLATES_DIR, template.file)
        end
      end
    end
  end
end
