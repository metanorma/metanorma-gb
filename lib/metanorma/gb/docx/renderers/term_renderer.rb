# frozen_string_literal: true

require "yaml"
require "metanorma/iso/docx"
require_relative "../../presentation/set2025"

module Metanorma
  module Gb
    module Docx
      module Renderers
        class TermRenderer < Metanorma::Iso::Docx::Renderers::TermRenderer
          DATA_DIR = File.expand_path("../../../../../data/gb", __dir__).freeze

          def initialize(template: Presentation::Set2025.template_for, **)
            super(**)
            @constructs = load_data("style_mapping").fetch("constructs")
            @styles = load_data("style_inventory").fetch("templates")
              .find { |entry| entry.fetch("file") == template.file }
              .fetch("styles")
          end

          private

          def render_term_number(term, doc)
            name = attribute_value(term, :fmt_name)
            return unless name

            style = term_number_style(name)
            para = build_paragraph(style)
            para.numbering(0) if style
            with_bookmark(term, para) do
              @inline_renderer.render_heading(name, para)
            end
            doc << para
          end

          def term_number_style(name)
            label = collect_all_text(name).strip
            return unless label.match?(/\A(?:\d+|[A-Z])(?:\.\d+)+\z/)

            template_style("term[#{label.count('.')}]", "paragraph")
          end

          def render_term_sources(term, doc)
            style = template_style("term/termsource", "character")
            term_sources(term).each do |source|
              para = build_paragraph(:body_text)
              @inline_renderer.render(source, para)
              apply_source_style(para, style) if style
              doc << para
            end
          end

          def apply_source_style(para, style)
            para.model.runs.each do |run|
              Uniword::Builder::RunBuilder.new(run).character_style(style)
            end
          end

          def template_style(key, type)
            name = @constructs.key(key)
            @styles.find do |style|
              style.fetch("name") == name && style.fetch("type") == type
            end&.fetch("id")
          end

          def load_data(name)
            YAML.safe_load_file(File.join(DATA_DIR, "#{name}.yml"))
          end
        end
      end
    end
  end
end
