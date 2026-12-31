# frozen_string_literal: true

require "yaml"

module Metanorma
  module Gb
    module Docx
      # The TCS 2010 template and its semantic style keys.
      module StyleMapping
        DATA_DIR = File.expand_path("../../../../data/gb", __dir__).freeze

        def self.template_path
          File.join(DATA_DIR, "template.docx")
        end

        def self.style_mapping_path
          File.join(DATA_DIR, "style_mapping.yml")
        end

        def self.load_mapping
          YAML.safe_load_file(style_mapping_path)
            .slice("paragraph_styles", "character_styles")
        end
      end
    end
  end
end
