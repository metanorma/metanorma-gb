# frozen_string_literal: true

require "isodoc/iso/docx"
require "moxml"
require_relative "../docx"
require_relative "../../../metanorma/gb/document"
require_relative "templates"
require_relative "cover_renderer"
require_relative "numbering"
require_relative "renderers/clause"
require_relative "renderers/list"
require_relative "renderers/term_renderer"
require_relative "renderers/references_renderer"
require_relative "renderers/table_renderer"
require_relative "renderers/figure_renderer"
require_relative "renderers/blocks"
require_relative "renderers/indexsect_renderer"
require_relative "../set2025"
require_relative "publication_template"

module IsoDoc
  module Gb
    module Docx
      # SET 2025 remains the processor default. The TCS 2010 template has
      # its own typed root, style resolver and body walker.
      class Adapter < IsoDoc::Iso::Docx::Adapter
        STYLE_MAPPING_CONFIG = File.expand_path(
          "../../../../data/gb/docx/style_mapping.yml", __dir__
        ).freeze

        # Notes and examples number within the nearest of these owners.
        BLOCK_SCOPES = [
          Metanorma::Iso::Document::Sections::IsoClauseSection,
          Metanorma::Iso::Document::Sections::IsoAnnexSection,
          Metanorma::Iso::Document::Sections::IsoTermsSection,
          Metanorma::Iso::Document::Terms::IsoTerm,
          Metanorma::Document::Components::Tables::TableBlock,
          Metanorma::Document::Components::AncillaryBlocks::FigureBlock,
        ].freeze

        # ISO blocks bind a single name and fmt-name. GB can supply one
        # per language, each with its own inline markup.
        CaptionSet = Data.define(:name, :fmt_name, :languages)

        # Registry entry for BlocksRenderer, which takes the owning scope
        # and the numbered flag on top of the registry's render(node, doc).
        BlockEntry = Struct.new(:blocks, :family, :scope, :numbered) do
          def render(block, doc)
            blocks.public_send("render_#{family}", block, doc,
                               clause: scope.call,
                               numbered: numbered.call(block))
          end
        end

        # The preface renderer walks the foreword, the introduction and each
        # preface clause without dispatching the section itself, so this
        # walker opens a block scope for each of them.
        PrefaceWalker = Struct.new(:walker, :scope) do
          def walk(section, doc)
            scope.call(section) { walker.walk(section, doc) }
          end
        end

        # The GB index renderer reads the presentation <indexsect>, which
        # isodoc already collected and sorted, rather than the typed model.
        # An index without that shape keeps the ISO rendering.
        IndexEntry = Struct.new(:renderer, :fallback, :source) do
          def render(indexsect, doc)
            section = source.call
            if presentation?(section, indexsect)
              renderer.render(section, doc)
            else
              fallback.render(indexsect, doc)
            end
          end

          private

          def presentation?(section, indexsect)
            section && Array(indexsect).map(&:id).include?(section["id"]) &&
              section.at_xpath("./*[local-name()='fmt-title' or " \
                               "local-name()='ul']")
          end
        end

        def initialize(template_path: nil,
                       style_mapping_config: STYLE_MAPPING_CONFIG, **)
          if tcs_template?(template_path)
            initialize_tcs
            return
          end

          @publication_path = publication_path(template_path)
          # SET 2025 styles must not inherit ISO DIS rendering overrides.
          super(template: :gb,
                template_path: template_path || Templates.template_path,
                style_mapping_config: style_mapping_config)
          load_template_numbering(style_mapping_config)
        end

        def convert_model(model, output_path, members: nil)
          return convert_tcs(model, output_path) if @template == :tcs

          # A caller can pass an independently built model with the same IDs.
          clear_captions unless model.equal?(@caption_model)
          super
        ensure
          clear_captions
        end

        private

        def clear_captions
          @caption_model = @table_captions = @figure_captions = nil
        end

        def convert_tcs(model, output_path)
          doc = tcs_document
          CoverRenderer.new(@resolver).render(model.cover, doc)
          doc.page_break unless doc.model.body.paragraphs.empty?
          Walker.new(resolver: @resolver).walk(model, doc, contents: true)
          Uniword::DocumentWriter.new(doc.model).save(output_path)
        end

        def tcs_template?(path)
          path && File.expand_path(path) == StyleMapping.template_path
        end

        def initialize_tcs
          @template = :tcs
          @template_path = StyleMapping.template_path
          @resolver = StyleResolver.new
        end

        def load_template_numbering(config)
          styles = YAML.safe_load_file(config).fetch("numbering_styles", {})
          @style_mapping.numbering.merge!(
            Numbering.template_ids(@template_path, styles),
          )
        end

        def tcs_document
          template = Uniword.load(@template_path)
          template.body = Uniword::Wordprocessingml::Body.new(
            section_properties: template.body.section_properties,
          )
          Uniword::Builder::DocumentBuilder.new(template)
        end

        def build_core_state(doc)
          super
          @document = doc
          @block_scopes = []
          @inline_renderer = Renderers::HeadingInlineRenderer.new(
            @context, @resolver, doc
          )
        end

        def register_section_renderers(registry)
          super
          registry.register(Metanorma::Iso::Document::Sections::IsoClauseSection,
                            new_renderer(Renderers::ClauseRenderer,
                                         template: term_template))
          registry.register(Metanorma::Iso::Document::Terms::IsoTerm,
                            new_renderer(Renderers::TermRenderer,
                                         template: term_template))
          register_references_renderer(registry)
        end

        def term_template
          Set2025::TEMPLATES.find do |entry|
            entry.file == File.basename(@template_path)
          end || Set2025.template_for
        end

        def register_references_renderer(registry)
          references = new_renderer(Renderers::ReferencesRenderer)
          registry.register(
            Metanorma::Standoc::Document::Sections::StandardReferencesSection,
            references,
          )
          registry.register(
            Metanorma::Document::Components::Sections::ReferencesSection,
            references,
          )
        end

        def register_block_renderers(registry)
          super
          template = Set2025::TEMPLATES.find do |entry|
            entry.file == File.basename(@template_path)
          end
          register_list_renderers(registry, template&.key || "national")
          register_table_figure(registry)
          register_notes_examples(registry, template&.key || "national")
        end

        def register_table_figure(registry)
          components = Metanorma::Document::Components
          tables = new_renderer(Renderers::TableRenderer,
                                template: term_template,
                                multilingual_captions: @table_captions)
          registry.register(components::Tables::TableBlock, tables)
          figures = new_renderer(Renderers::FigureRenderer,
                                 template: term_template,
                                 multilingual_captions: @figure_captions,
                                 image_renderer: @image_renderer.method(:call))
          registry.register(components::AncillaryBlocks::FigureBlock, figures)
        end

        def register_notes_examples(registry, template)
          components = Metanorma::Document::Components
          blocks = new_renderer(Renderers::BlocksRenderer,
                                document: @document, template: template,
                                english_paragraphs: @english_note_paragraphs)
          scope = -> { @block_scopes.last&.object_id }
          numbered = method(:numbered_block?)
          registry.register(components::Blocks::NoteBlock,
                            BlockEntry.new(blocks, "note", scope, numbered))
          registry.register(components::AncillaryBlocks::ExampleBlock,
                            BlockEntry.new(blocks, "example", scope, numbered))
        end

        # The presentation label carries a number only when isodoc numbered
        # the block (注 1 / 示例 1); a lone note or example is unnumbered.
        def numbered_block?(block)
          primary = Array(attribute_value(block, :fmt_name)).first
          collect_all_text(primary).match?(/\d/)
        end

        def dispatch(node, doc)
          return super unless BLOCK_SCOPES.any? { |klass| node.is_a?(klass) }

          block_scope(node) { super }
        end

        def block_scope(node)
          @block_scopes.push(node)
          yield
        ensure
          @block_scopes.pop
        end

        def build_zone_renderers
          super
          @preface_renderer = scoped_preface_renderer
          @indexsect_renderer = IndexEntry.new(
            Renderers::IndexsectRenderer.new(
              inline_renderer: @inline_renderer, context: @context,
              template: term_template
            ),
            @indexsect_renderer,
            -> { @indexsect },
          )
        end

        def scoped_preface_renderer
          IsoDoc::Iso::Docx::PrefaceRenderer.new(
            resolver: @resolver, context: @context,
            inline_renderer: @inline_renderer,
            walker: PrefaceWalker.new(@walker, method(:block_scope))
          )
        end

        def register_list_renderers(registry, template)
          lists = Metanorma::Document::Components::Lists
          registry.register(
            lists::OrderedList,
            new_renderer(Renderers::OrderedListRenderer, template: template),
          )
          registry.register(
            lists::UnorderedList,
            new_renderer(Renderers::UnorderedListRenderer, template: template),
          )
        end

        def visit_root(model, doc)
          @publication = publication_template(model, doc)
          @publication ? render_publication(model, doc) : super
          style_breaks(doc)
        end

        # ISO and Uniword insert standalone section and page breaks without
        # a paragraph style. Keep their break properties intact.
        def style_breaks(doc)
          style = @resolver.paragraph_style!(:body_text)
          doc.model.body.paragraphs.each do |paragraph|
            next if paragraph.style || !break_paragraph?(paragraph)

            paragraph.properties ||=
              Uniword::Wordprocessingml::ParagraphProperties.new
            paragraph.properties.style = style
          end
        end

        def break_paragraph?(paragraph)
          return true if paragraph.properties&.section_properties

          paragraph.runs.any? do |run|
            Array(run.break).any? { |br| br.type == "page" }
          end
        end

        def render_publication(model, doc)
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

        # The processor selects the stripped national DOCX for Uniword.
        # Its editable cover lives in the corresponding SET 2025 DOTX.
        def publication_path(path)
          return unless path
          return path if File.dirname(path) == Set2025::TEMPLATES_DIR
          return unless path == Templates::NATIONAL

          File.join(Set2025::TEMPLATES_DIR, Set2025.template_for.file)
        end

        def publication_template(model, doc)
          return unless @publication_path
          return if IsoDoc::Iso::Docx::AmendmentDoctype.amendment?(model)

          fields = @cover_renderer.publication_fields_for(model.bibdata, doc)
          return unless fields

          PublicationTemplate.new(@publication_path, fields,
                                  @resolver.paragraph_style!(:body_text))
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
          xml = source_xml(source)
          return Model::Root.from_xml(xml) if @template == :tcs

          read_presentation_options(Moxml.new.parse(xml, strict: false))
          prepared = flatten_number_stems(xml)
          model = parse_model_with_ordering(Metanorma::Gb::Document::Root,
                                            prepared)
          read_captions(model, Moxml.new.parse(prepared, strict: false))
          model
        end

        def source_xml(source)
          return source.to_s unless source.is_a?(String) && File.exist?(source)

          File.read(source, encoding: "utf-8")
        end

        def read_presentation_options(document)
          @english_note_paragraphs = english_note_paragraphs(document)
          # Reuse the localized multipart title composed by presentation XML.
          @drafting_explanation_title = document
            .at_xpath("//*[local-name()='gb-drafting-explanation-title']")&.text
          # The ISO parser prunes metanorma-extension before model binding.
          @omit_contents = document
            .at_xpath("//*[local-name()='doc-toc-heading-levels']")&.text == "0"
          @indexsect = document.root
            &.at_xpath("./*[local-name()='indexsect']")
        end

        def read_captions(model, document)
          @caption_model = model
          @table_captions = multilingual_captions(document, "table")
          @figure_captions = multilingual_captions(document, "figure")
        end

        def multilingual_captions(document, element)
          path = "//*[local-name()='#{element}'][@id]" \
                 "[*[local-name()='name'][@language or position()=2] or " \
                 "*[local-name()='fmt-name'][@language or position()=2]]"
          document.xpath(path).to_h do |block|
            [block["id"], caption_set(block)]
          end
        end

        def caption_set(block)
          inline = Metanorma::Document::Components::Inline
          names = block.xpath("./*[local-name()='name']")
          labels = block.xpath("./*[local-name()='fmt-name']")
          CaptionSet.new(
            names.map { |n| inline::NameWithIdElement.from_xml(n.to_xml) },
            labels.map { |n| inline::FmtNameElement.from_xml(n.to_xml) },
            caption_languages(names, labels),
          )
        end

        # Older caption models discard the language during binding.
        def caption_languages(names, labels)
          languages = names.map { |node| node["language"] }
          labels.each_with_index { |node, i| languages[i] = node["language"] }
          languages
        end

        # The presentation captions are per language, while their paragraphs
        # can be interleaved. Keep the paragraph positions within each note.
        def english_note_paragraphs(document)
          notes = "//*[local-name()='note'][@id]" \
                  "[*[local-name()='fmt-name'][@language='en']]"
          path = "./*[local-name()='p'] | " \
                 "./*[local-name()='semx']/*[local-name()='p']"
          document.xpath(notes).to_h do |note|
            languages = note.xpath(path).map { |para| para["language"] }
            positions = languages.each_index.select { |i| languages[i] == "en" }
            [note["id"], positions]
          end
        end
      end
    end
  end
end
