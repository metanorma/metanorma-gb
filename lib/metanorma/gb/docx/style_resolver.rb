# frozen_string_literal: true

module Metanorma
  module Gb
    module Docx
      # Resolve semantic keys to Word style IDs in the TCS template.
      class StyleResolver
        attr_reader :mapping

        def initialize(mapping_data = StyleMapping.load_mapping)
          @mapping = mapping_data
        end

        def paragraph_style(key)
          mapping.fetch("paragraph_styles").fetch(key.to_s) do
            raise Errors::UnknownStyleError,
                  "no paragraph_style mapping for #{key.inspect}"
          end
        end

        def lookup(key)
          mapping.fetch("paragraph_styles")[key.to_s] ||
            mapping.fetch("character_styles")[key.to_s]
        end
      end
    end
  end
end
