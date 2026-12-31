# frozen_string_literal: true

require "yaml"

module Metanorma
  module Gb
    module Docx
      # Emits the paragraph that supplies the body header's STYLEREF field.
      class CoverIdentifier
        DATA_DIR = File.expand_path("../../../../data/gb", __dir__).freeze

        def initialize(template:)
          constructs = load_data("style_mapping").fetch("constructs")
          style_name = constructs.key("cover/identifier")
          @style_id = template_styles(template).find do |style|
            style.fetch("name") == style_name &&
              style.fetch("type") == "paragraph"
          end.fetch("id")
        end

        # The caller supplies a builder inside the cover, with w in scope.
        def render(xml, docidentifier:)
          xml["w"].p do
            xml["w"].pPr { xml["w"].pStyle("w:val" => @style_id) }
            xml["w"].r { xml["w"].t(docidentifier) }
          end
        end

        private

        def template_styles(template)
          load_data("style_inventory").fetch("templates").find do |entry|
            entry.fetch("file") == template.file
          end.fetch("styles")
        end

        def load_data(name)
          YAML.safe_load_file(File.join(DATA_DIR, "#{name}.yml"))
        end
      end
    end
  end
end
