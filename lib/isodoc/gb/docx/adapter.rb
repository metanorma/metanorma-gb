# frozen_string_literal: true

require "isodoc/iso/docx"
require "metanorma/gb/document"
require_relative "templates"
require_relative "../set2025"
require_relative "cover_renderer"
require_relative "publication_template"

module IsoDoc
  module Gb
    module Docx
      # Render the GB typed model using the selected SET 2025 template.
      class Adapter < IsoDoc::Iso::Docx::Adapter
        STYLE_MAPPING_CONFIG = File.expand_path(
          "../../../../data/gb/docx/style_mapping.yml", __dir__
        ).freeze

        def initialize(template_path: Templates.template_path,
                       style_mapping_config: STYLE_MAPPING_CONFIG, **)
          # SET 2025 styles must not inherit ISO DIS rendering overrides.
          super(template: :gb, template_path: template_path,
                style_mapping_config: style_mapping_config)
        end

        private

        def visit_root(model, doc)
          @publication = publication_template(model, doc)
          return super unless @publication

          # SET 2025 has a cover and one body, without ISO's third section.
          @context.text_width = @section_manager.text_width(:body)
          if model.annotation_container
            @comment_renderer.render(model.annotation_container,
                                     doc)
          end
          render_front_matter(model, doc)
          render_body(model, doc)
        end

        def render_body(model, doc)
          @middle_title_renderer.render(model, doc)
          visit_sections(model.sections, doc) if model.sections
          model.annex&.each { |annex| dispatch(annex, doc) }
          visit_bibliography(model.bibliography, doc) if model.bibliography
          render_end_matter(model, doc)
        end

        def render_end_matter(model, doc)
          @colophon_renderer.render(model.colophon, doc) if model.colophon
          @indexsect_renderer.render(model.indexsect, doc) if model.indexsect
        end

        def publication_template(model, doc)
          return unless File.dirname(@template_path) == Set2025::TEMPLATES_DIR
          return if IsoDoc::Iso::Docx::AmendmentDoctype.amendment?(model)

          fields = @cover_renderer.publication_fields_for(model.bibdata, doc)
          PublicationTemplate.new(@template_path, fields) if fields
        end

        def render_front_matter(model, doc)
          @boilerplate_renderer.render_license(model.boilerplate, doc)
          @boilerplate_renderer.render_copyright(model.boilerplate, doc)
          unless @omit_contents
            @toc_builder.render(model, doc)
            doc.page_break
          end
          @preface_renderer.render(model.preface, doc) if model.preface
        end

        def save_document(model, output_path)
          result = super
          @publication&.apply(output_path) unless mhtml_output?(output_path)
          result
        end

        def build_top_level_renderers
          super
          @cover_renderer = CoverRenderer.new(
            drafting_explanation_title: @drafting_explanation_title,
          )
        end

        def parse_xml(source)
          xml = if source.is_a?(String) && File.exist?(source)
                  File.read(source, encoding: "utf-8")
                else
                  source.to_s
                end
          read_presentation_options(Nokogiri::XML(xml))
          parse_model_with_ordering(Metanorma::Gb::Document::Root,
                                    flatten_number_stems(xml))
        end

        def read_presentation_options(document)
          # Reuse the localized multipart title composed by presentation XML.
          @drafting_explanation_title = document
            .at_xpath("//*[local-name()='gb-drafting-explanation-title']")&.text
          # The ISO parser prunes metanorma-extension before model binding.
          @omit_contents = document
            .at_xpath("//*[local-name()='doc-toc-heading-levels']")&.text == "0"
        end
      end
    end
  end
end
