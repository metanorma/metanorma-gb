# frozen_string_literal: true

require "gb_agencies"
require "metanorma/iso/document"

module Metanorma
  module Gb
    module Document
      # The GB document builder over the ISO document vocabulary: the GB
      # bibliographic record (Relaton GB), the GB section classification
      # conventions and the drafting foreword credits.
      class Builder < ::Metanorma::Iso::Document::Builder
        C = ::Metanorma::Document::Components

        # The GB section-type names the legacy converter's
        # preface_main_filter distinguishes. Once a main section has
        # started, a later preface title is a plain clause.
        MAIN_CLAUSE_NAMES = [
          "normative references", "terms and definitions", "scope",
          "symbols and abbreviated terms", "clause", "bibliography"
        ].freeze
        PREFACE_CLAUSE_NAMES = %w[
          abstract foreword introduction metanorma-extension termdocsource
          metanorma-extension acknowledgements executivesummary
        ].freeze

        # The title-to-type mapping the legacy GB converter applied.
        SECTION_TYPES = {
          "前言" => "foreword",
          "致謝" => "acknowledgements",
          "引言" => "introduction",
          "范围" => "scope",
          "规范性引用文件" => "normative references",
          "术语和定义" => "terms and definitions",
          "术语、定义、符号、代号和缩略语" => "terms and definitions",
          "符号、代号和缩略语" => "symbols and abbreviated terms",
          "参考文献" => "bibliography",
          "致谢" => "acknowledgements",
          "terms, definitions, symbols and abbreviated terms" => "terms and definitions",
          "terms, definitions, symbols and abbreviations" => "terms and definitions",
          "terms, definitions and symbols" => "terms and definitions",
          "terms, definitions and abbreviations" => "terms and definitions",
          "terms, definitions and abbreviated terms" => "terms and definitions",
          "terms and definitions" => "terms and definitions",
          "symbols and abbreviated terms" => "symbols and abbreviated terms",
          "symbols" => "symbols and abbreviated terms",
          "abbreviated terms" => "symbols and abbreviated terms",
          "abbreviations" => "symbols and abbreviated terms",
          "symbols and abbreviations" => "symbols and abbreviated terms",
          "acknowledgements" => "acknowledgements",
          "acknowledgments" => "acknowledgements",
          "executive summary" => "executivesummary",
          "executive-summary" => "executivesummary",
          "executive_summary" => "executivesummary",
          "misc-container" => "metanorma-extension",
          "metanorma-extension" => "metanorma-extension",
        }.freeze

        # Drafting organization roles, in the order the legacy foreword
        # credits list them, with their i18n label keys.
        DRAFTING_ORGANIZATION_ROLES = {
          "proposer" => :foreword_proposer,
          "authority" => :foreword_authority,
          "author" => :foreword_drafting_orgs,
        }.freeze

        autoload :Bibdata, "#{__dir__}/builder/bibdata"

        private

        # The GB bibliographic record: the Relaton GB item built from the
        # document attributes.
        def bibliography_data(_document)
          raise ArgumentError,
                "The GB document model needs the flavor converter" unless @converter

          Bibdata.build(@node, converter: @converter)
        end

        # The GB body build: classify the top-level sections as the legacy
        # GB converter did, build the body, then add the drafting credits
        # to the foreword.
        def build_body(root, body)
          @gb_top_types = gb_top_level_types(body)
          super
          append_foreword_drafting(root)
          root
        end

        # The top-level section type the legacy GB converter assigned;
        # nested sections keep the shared classification, except that a
        # definitions subsection is itself a definitions section (the legacy
        # symbols_parse recurses into its subclauses).
        def clause_type(node)
          if @gb_in_definitions && node.is_a?(CORE::SectionElement)
            return gb_definitions_entry(node)
          end
          return @gb_top_types[node.object_id] if @gb_top_types&.key?(node.object_id)

          super
        end

        # Track that the section content being built is inside a
        # definitions section so its subclauses become nested definitions.
        def build_definitions_section(node, type = nil)
          previous = @gb_in_definitions
          @gb_in_definitions = true
          super
        ensure
          @gb_in_definitions = previous
        end

        # Only a top-level section can be an annex; a nested section carrying
        # an appendix style stays an ordinary clause (the legacy converter
        # checks level == 1).
        def appendix_section?(node)
          node.level.to_i == 1 && super
        end

        # Ceradoc 3.0.58 parses a table cell beginning with `=` (e.g.
        # `|=TCM2_RC_VALUE|`) as a HeaderElement; the legacy cell text keeps
        # the cell as text, including the leading `=`.
        def block(parent, node, path)
          if node.is_a?(CORE::HeaderElement)
            text = "=#{node.title}"
            paragraph = C::Paragraphs::ParagraphBlock.new(
              id: "_#{Metanorma::Utils.random_uuid}",
            )
            append(paragraph, "#text", text)
            return append(parent, "p", paragraph)
          end

          super
        end

        # GB has its own XML boilerplate template (boilerplate.xml, with
        # Liquid conditionals), not the ISO AsciiDoc one.
        def add_boilerplate(root)
          return unless root.class.attributes.key?(:boilerplate)

          root.boilerplate = gb_boilerplate(root)
        end

        def gb_boilerplate(_root)
          path = File.expand_path("../boilerplate.xml", __dir__)
          return ::Metanorma::Standoc::Document::Boilerplate.new unless
            File.file?(path)

          template = Liquid::Template.parse(File.read(path, encoding: "UTF-8"))
          rendered = template.render("stage" => gb_boilerplate_stage)
          return ::Metanorma::Standoc::Document::Boilerplate.new if
            rendered.gsub(%r{</?boilerplate>}, "").strip.empty?

          ::Metanorma::Standoc::Document::Boilerplate.from_xml(rendered)
        rescue StandardError
          ::Metanorma::Standoc::Document::Boilerplate.new
        end

        def gb_boilerplate_stage
          value = @node&.attr("status") || @node&.attr("docstage")
          value = "60" if value.nil? || value.empty?
          value.match?(/\A\d+\z/) ? value.to_i : value
        end

        # ---- top-level section classification -----------------------------

        def gb_top_level_types(body)
          types = {}
          preface = true
          seen = []
          Array(body).each do |node|
            next unless node.is_a?(CORE::SectionElement)

            raw = gb_section_raw_type(node)
            ret = gb_sectiontype_streamline(raw)
            unless gb_role_style?(node, "preface")
              preface = false if MAIN_CLAUSE_NAMES.include?(ret)
              preface = false if
                (PREFACE_CLAUSE_NAMES & (seen + [ret])).empty?
            end
            filtered = gb_preface_filter(ret, preface)
            seen << filtered unless filtered.nil?
            types[node.object_id] = gb_type_entry(filtered, node)
          end
          types
        end

        def gb_section_raw_type(node)
          return "abstract" if attribute_value(node, "style") == "abstract"

          heading = attribute_value(node, "heading")
          return heading.downcase unless heading.nil? || heading.empty?

          section_title(node).downcase.sub(/\.\z/, "").strip
        end

        def gb_sectiontype_streamline(ret)
          SECTION_TYPES[ret] || ret
        end

        def gb_preface_filter(ret, preface)
          if preface && MAIN_CLAUSE_NAMES.include?(ret)
            nil
          elsif !preface && PREFACE_CLAUSE_NAMES.include?(ret)
            nil
          else
            ret
          end
        end

        def gb_role_style?(node, value)
          attribute_value(node, "role") == value ||
            attribute_value(node, "style") == value
        end

        def gb_type_entry(type, node = nil)
          return nil if type.nil?

          element = type
          attrs = {}
          variant = nil
          case type
          when "foreword", "introduction"
            element = "preface"
          when "abstract"
            element = "abstract"
          when "acknowledgements"
            element = "acknowledgements"
          when "executivesummary"
            type = "executive-summary"
            element = "executive_summary"
          when "scope"
            element = "clause"
            attrs = { "type" => "scope" }
          when "normative references"
            type = "normative-references"
            element = "references"
            attrs = { "normative" => true }
          when "terms and definitions"
            type = "terms"
            element = "terms"
          when "symbols and abbreviated terms"
            type = "definitions"
            element = "definitions"
            variant = node && gb_definitions_variant(node)
          when "bibliography"
            element = "references"
            attrs = { "normative" => false }
          end
          ::Metanorma::Document::ClauseTypes::Entry.new(
            type: type, element: element, attributes: attrs,
            variant: variant, language: nil,
          )
        end

        def gb_definitions_entry(node)
          ::Metanorma::Document::ClauseTypes::Entry.new(
            type: "definitions", element: "definitions", attributes: {},
            variant: gb_definitions_variant(node), language: nil,
          )
        end

        def gb_definitions_variant(node)
          case gb_section_raw_type(node)
          when "symbols", "符号" then "symbols"
          when "abbreviated terms", "abbreviations", "代号和缩略语"
            "abbreviated_terms"
          end
        end

        # ---- drafting foreword credits ------------------------------------

        def append_foreword_drafting(root)
          return if @node&.attr?("keep-boilerplate")
          return if gb_drafting_explanation?
          return if @node&.attr("semantic-metadata-headless") == "true"

          sentences = foreword_drafting_sentences(root)
          return if sentences.empty?

          foreword = ensure_drafting_foreword(root)
          existing = Array(foreword.paragraphs).map do |paragraph|
            drafting_text(Array(paragraph.text).join)
          end
          (sentences - existing).each do |sentence|
            paragraph = C::Paragraphs::ParagraphBlock.new(
              id: "_#{Metanorma::Utils.random_uuid}",
            )
            append(paragraph, "#text", sentence)
            append(foreword, "p", paragraph)
          end
        end

        def gb_drafting_explanation?
          @node&.attr("doctype") == "drafting-explanation"
        end

        # GB stages use the literal "published" for a published standard;
        # the ISO legacy predicate counts only numeric stages >= 60, and GB
        # inherits it.
        def extension_stage_published(root)
          declared = @node&.attr("docstage-published")
          unless declared.nil?
            return declared == "true" ? "true" : "false"
          end

          stage = root.bibdata&.status&.stage&.content.to_s
          published = stage.to_i.positive? && stage.to_i >= 60
          published ? "true" : "false"
        end

        def ensure_drafting_foreword(root)
          root.preface ||= ::Metanorma::Iso::Document::Sections::IsoPreface.new
          existing = Array(root.preface.foreword).first
          return existing if existing

          foreword = ::Metanorma::Iso::Document::Sections::IsoForewordSection.new
          label = drafting_label(:foreword)
          foreword.title = title_element(label) if label && !label.empty?
          append(root.preface, "foreword", foreword)
          foreword
        end

        def foreword_drafting_sentences(root)
          bibdata = root.bibdata
          return [] unless bibdata

          language = @node&.attr("language") || "zh"
          separator = language == "en" ? ", " : "、"
          names = DRAFTING_ORGANIZATION_ROLES.to_h do |role, key|
            [key, role_names(bibdata, role, language)]
          end.merge(foreword_drafters: drafter_names(bibdata, language))
          names.filter_map do |key, list|
            next if list.empty?

            label = drafting_label(key) or next
            label.sub("{{ var1 }}") { list.join(separator) }
          end
        end

        def role_names(bibdata, role, language)
          Array(bibdata.contributor).filter_map do |contributor|
            next unless Array(contributor.role).any? do |entry|
              entry.type.to_s == role
            end

            organization = contributor.organization or next
            drafting_name(organization.name, language)
          end.uniq
        end

        def drafter_names(bibdata, language)
          Array(bibdata.contributor).filter_map do |contributor|
            next unless Array(contributor.role).any? do |entry|
              entry.type.to_s == "author"
            end

            person = contributor.person or next
            name = person.name or next
            drafting_name([name.completename].compact, language) ||
              drafting_name([name.surname].compact, language)
          end.uniq
        end

        def drafting_name(names, language)
          list = Array(names).reject do |name|
            drafting_text(name.content.to_s).empty?
          end
          return nil if list.empty?

          preferred = list.find { |name| name.language.to_s == language }
          drafting_text((preferred || list.first).content.to_s)
        end

        def drafting_text(text)
          text.gsub(/[[:space:]]+/, " ").strip
        end

        def drafting_label(key)
          @converter&.i18n&.public_send(key)
        rescue StandardError
          document_label(key.to_s)
        end
      end
    end
  end
end

# The GB label pack layers over the core and ISO packs for document labels
# (term_def_boilerplate, foreword, reference prefaces). Registered after the
# ISO builder loads its own pack directory so the GB pack wins.
::Metanorma::Document::Builder::Labels.register_pack_dir(
  File.expand_path("../i18n", __dir__),
)
