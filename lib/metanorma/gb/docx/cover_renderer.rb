# frozen_string_literal: true

require "yaml"
require "gb_agencies"
require_relative "../i18n"

module Metanorma
  module Gb
    module Docx
      # Render SET 2025 cover constructs from the typed GB bibliography.
      class CoverRenderer
        include Metanorma::Iso::Docx::ModelUtils

        DATA_DIR = File.expand_path("../../../../data/gb", __dir__).freeze
        EQUIVALENCES = {
          "identical" => "IDT", "equivalent" => "MOD", "nonequivalent" => "NEQ"
        }.freeze

        def initialize(drafting_explanation_title: nil)
          @drafting_explanation_title = drafting_explanation_title
          @constructs = YAML.safe_load_file(File.join(DATA_DIR,
                                                      "style_mapping.yml"))
            .fetch("constructs")
          layouts = YAML.safe_load_file(File.join(DATA_DIR, "cover_layout.yml"))
          layout = layouts.fetch("templates")
            .find { |entry| entry.fetch("key") == "national" }
          @cover_styles = layout.fetch("paragraphs").map do |p|
            p.fetch("name")
          end.uniq
        end

        def render(bibdata, doc)
          return unless bibdata

          prepare(bibdata, doc)
          fields.each do |construct, text|
            render_field(doc, construct, text) unless text.to_s.strip.empty?
          end
        end

        # Drafts and drafting explanations use the separate, stage-specific
        # cover above. The shipped forms describe published standards.
        def publication_fields_for(bibdata, doc)
          return unless bibdata

          prepare(bibdata, doc)
          return if drafting_explanation? || draft_category

          fields.merge("prefix" => gbtype[1])
        end

        private

        def prepare(bibdata, doc)
          @bib = bibdata
          @language = document_language
          script = @language == "zh" ? "Hans" : "Latn"
          @labels = Metanorma::Gb::I18n.new(@language, script).get
          @styles = paragraph_styles(doc)
        end

        def paragraph_styles(doc)
          doc.model.styles_configuration.styles
            .select { |style| style.type == "paragraph" }
            .to_h { |style| [style.name&.val, style.styleId] }
        end

        def document_language
          current = @bib.language.find { |lang| lang.current.to_s == "true" }
          (current || @bib.language.first)&.value || "zh"
        end

        def render_field(doc, construct, text)
          paragraph = Uniword::Builder::ParagraphBuilder.new
          paragraph.style = style_id(construct)
          paragraph << text
          doc << paragraph
        end

        def style_id(construct)
          names = @constructs.select do |_, values|
            Array(values).include?("cover/#{construct}")
          end.keys
          # Prefer styles actually used by the national cover; use the
          # mapped dedicated style for fields absent from the static cover.
          name = ((@cover_styles & names) | names)
            .find { |candidate| @styles.key?(candidate) }
          @styles.fetch(name) do
            raise KeyError, "No SET 2025 paragraph style for cover/#{construct}"
          end
        end

        def fields
          return drafting_explanation_fields if drafting_explanation?

          classification_fields.merge(identity_fields).merge(publication_fields)
        end

        def drafting_explanation?
          Array(@bib.ext&.doctype_element)
            .any? { |doctype| doctype.value == "drafting-explanation" }
        end

        def drafting_explanation_fields
          {
            "identifier" => @bib.doc_identifier.find do |id|
              id.type == "gb"
            end&.value,
            "title" => @drafting_explanation_title,
            "draft-category" => draft_category,
          }
        end

        def classification_fields
          {
            "ics" => labelled("ICS", @bib.cover_ics),
            "ccs" => labelled("CCS", Array(@bib.ext&.ccs).join(", ")),
            "security-classification" => security,
          }
        end

        def identity_fields
          identifier = @bib.doc_identifier.find { |id| id.type == "gb" }
          {
            "kind" => agencies.standard_class(*gbtype),
            "identifier" => identifier&.value,
            "identifier-replaces" => replaces,
            "title" => @bib.title_for("zh")&.to_s,
            "title[@language=en]" => @bib.title_for("en")&.to_s,
          }
        end

        def publication_fields
          {
            "conformity" => conformity,
            "draft-category" => draft_category,
            "draft-metadata" => completion_line,
            "date-issued" => date_line(%w[published issued],
                                       "publicationdate_lbl"),
            "date-implemented" => date_line(%w[implemented implementation],
                                            "implementationdate_lbl"),
            "issuer" => issuer || agencies.standard_agency1(*gbtype),
          }
        end

        def labelled(label, value)
          "#{label} #{value}" unless value.to_s.strip.empty?
        end

        def gbtype
          type = @bib.ext&.gbtype
          [type&.gbscope || "national", type&.gbprefix || "GB",
           agency_mandate(type&.gbmandate)]
        end

        def agency_mandate(mandate)
          # gb-agencies calls the GB schema's "guidelines" mandate "guide".
          mandate == "guidelines" ? "guide" : (mandate || "mandatory")
        end

        def agencies
          GbAgencies::Agencies.new(@language, @labels, issuer)
        end

        def issuer
          text = @bib.contributor.filter_map do |entry|
            next unless entry.role.any? { |role| role.type == "issuer" }

            issuer_name(entry.organization)
          end.join(" ")
          text unless text.empty?
        end

        def issuer_name(organization)
          names = Array(organization&.name)
          name = names.find do |candidate|
            Array(candidate.language).include?(@language)
          end || names.first
          text = Array(name&.content).join.strip
          text unless text.empty?
        end

        def security
          value = @bib.ext&.security_classification
          return if value.to_s.empty?

          "#{@labels['security_lbl']}#{@language == 'zh' ? '：' : ': '}#{value}"
        end

        # A replaced document cited with a locality (some of its clauses)
        # is only partly replaced: 部分代替.
        def replaces
          relations = @bib.relation.select { |r| r.type == "obsoletes" }
          identifiers = relations.filter_map { |r| relation_identifier(r) }
          partly = relations.any? do |relation|
            Array(attribute_value(relation, :bib_locality)).any?
          end
          label = partly ? "partly_supercedes_lbl" : "supercedes_lbl"
          labelled(@labels[label], identifiers.join(", "))
        end

        def relation_identifier(relation)
          relation.bibitem&.docidentifier&.find do |id|
            id.scope.to_s.empty? && id.type != "metanorma-ordinal"
          end&.id
        end

        def relation_description(relation)
          Array(relation.description).map { |text| collect_all_text(text) }.join
        end

        def conformity
          @bib.relation.filter_map do |relation|
            next unless relation.type == "adoptedFrom"

            equivalence = EQUIVALENCES[relation_description(relation)]
            identifier = relation_identifier(relation)
            next if equivalence.nil? || identifier.to_s.empty?

            "#{identifier}#{@language == 'zh' ? '，' : ', '}#{equivalence}"
          end.join("; ")
        end

        def draft_category
          stage = document_stage
          return unless stage && stage.to_i < 60

          parenthesize(@labels["draft_categories"]&.[](draft_key(stage)))
        end

        def draft_key(stage)
          key = @bib.ext&.draft_category
          key.to_s.empty? ? @labels["stage_categories"]&.[](stage.to_s) : key
        end

        def document_stage
          Array(@bib.status&.stage).map(&:value).flatten
            .find { |value| /\A\d/.match?(value.to_s) }
        end

        def parenthesize(label)
          return if label.to_s.empty?

          @language == "zh" ? "（#{label}）" : "(#{label})"
        end

        # The draft manuscript line （本稿完成日期：2018-08-08） under the
        # draft category, as on the HTML cover.
        def completion_line
          return unless draft_category

          date = date_text(%w[created updated])
          parenthesize("#{@labels['completion_date']}#{date}") if date
        end

        def date_line(types, label)
          text = date_text(types)
          "#{text} #{@labels[label]}" if text
        end

        def date_text(types)
          @bib.date.each do |date|
            next unless types.include?(date.type)

            text = (date.on || date.from)&.content
            return text unless text.to_s.empty?
          end
          nil
        end
      end
    end
  end
end
