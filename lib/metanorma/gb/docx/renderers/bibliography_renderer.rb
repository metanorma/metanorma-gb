# frozen_string_literal: true

require "yaml"
require "metanorma/iso/docx"
require_relative "../../presentation/set2025"

module Metanorma
  module Gb
    module Docx
      module Renderers
        # Keep the presentation label and inline content supplied by ISO.
        class BibliographyRenderer < Metanorma::Iso::Docx::Renderers::BibliographyRenderer
          DATA_DIR = File.expand_path("../../../../../data/gb", __dir__).freeze

          def initialize(template: Presentation::Set2025.template_for, **)
            super(**)
            @entry_style = template_entry_style(template)
          end

          private

          def bib_item_style
            @context.in_normative ? super : @entry_style
          end

          def render_bib_entry_content(bibitem, para)
            # The template style inherits [%1] numbering. Suppress it because
            # Presentation XML already supplies the complete [N] label.
            para.numbering(0) unless @context.in_normative
            super
          end

          def template_entry_style(template)
            style_name = load_data("style_mapping").fetch("constructs")
              .key("bibliography/bibitem")
            inventory = load_data("style_inventory").fetch("templates")
              .find { |entry| entry.fetch("file") == template.file }
            inventory.fetch("styles").find do |style|
              style.fetch("name") == style_name &&
                style.fetch("type") == "paragraph"
            end.fetch("id")
          end

          def load_data(name)
            YAML.safe_load_file(File.join(DATA_DIR, "#{name}.yml"))
          end
        end
      end
    end
  end
end
