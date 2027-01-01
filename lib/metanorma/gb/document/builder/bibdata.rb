# frozen_string_literal: true

require "gb_agencies"
require "relaton/gb"

module Metanorma
  module Gb
    module Document
      class Builder
        # The GB bibliographic record: the Relaton GB item built from the
        # document attributes — the GB titles, the GB docidentifier, the
        # contributors (including the GB committee), the GB extension
        # (gbtype, gbcommittee, ccs, plannumber, security classification,
        # draft category) and the equivalence/obsoletes relations.
        class Bibdata < ::Metanorma::Iso::Document::Builder::Bibdata
          B = ::Relaton::Bib
          GB = ::Relaton::Gb

          DRAFT_CATEGORIES = {
            "工作组讨论稿" => "working-group-discussion",
            "working group discussion draft" => "working-group-discussion",
            "征求意见稿" => "draft-for-comments",
            "draft for comments" => "draft-for-comments",
            "送审讨论稿" => "review-discussion",
            "draft for review discussion" => "review-discussion",
            "送审稿" => "draft-for-review",
            "draft for review" => "draft-for-review",
            "报批稿" => "draft-for-approval",
            "draft for approval" => "draft-for-approval",
          }.freeze

          def self.build(node, converter: nil)
            new(node, converter).build
          end

          def build
            item = GB::ItemData.new(
              type: "standard",
              title: titles,
              docidentifier: identifiers,
              docnumber: attr("docnumber"),
              contributor: contributors,
              language: [language],
              script: [script],
              status: status,
              copyright: copyright,
              date: dates,
              source: sources,
              edition: edition,
              version: version,
              keyword: keywords,
              relation: relations,
              ext: extension,
            )
            item.schema_version = nil
            item
          end

          private

          def language
            value = attr("language")
            value.nil? || value.empty? ? "zh" : value
          end

          def script
            value = attr("script")
            value.nil? || value.empty? ? Metanorma::Utils.default_script(language) : value
          end

          # ---- titles ----

          def titles
            list = []
            %w(en zh).each do |lang|
              gb_title_full(list, lang)
              gb_title_component(list, lang, "title-intro")
              gb_title_component(list, lang, "title-main")
              gb_title_component(list, lang, "title-part")
            end
            list
          end

          def gb_title_full(list, lang)
            title = attr("title-main-#{lang}")
            intro = attr("title-intro-#{lang}")
            part = attr("title-part-#{lang}")
            return if title.nil? && intro.nil? && part.nil?

            full = title.to_s
            full = "#{intro} -- #{full}" if intro
            full = "#{full} -- #{part}" if part
            add_gb_title(list, replace_title(full), lang, "main")
          end

          def gb_title_component(list, lang, component)
            value = attr("#{component}-#{lang}")
            return if value.nil? || value.empty?

            add_gb_title(list, replace_title(value), lang, component)
          end

          def add_gb_title(list, text, language, type)
            return if text.nil? || text.empty?

            list << B::Title.new(type: type, content: text,
                                 language: language, format: "plain")
          end

          def replace_title(text)
            ::Metanorma::Document::Builder::Source::AsciiDoc::Replacements
              .apply(text)
          end

          # ---- identifiers ----

          def identifiers
            return [] unless attr("docnumber")

            raw = attr("docnumber").to_s
            part = attr("partnumber")
            raw += ".#{part}" if part && !part.empty?
            raw = with_year(raw)
            [GB::Docidentifier.new(type: "gb",
                                   content: clean_identifier(raw))]
          end

          def with_year(raw)
            stage = attr("docstage")
            return raw if stage && stage.to_i < 60

            year = attr("copyright-year")
            year && !year.empty? ? "#{raw}—#{year}" : raw
          end

          def clean_identifier(raw)
            agency.docidentifier(gb_scope, gb_prefix, gb_mandate, nil, raw)
              .to_s.gsub("&#x2002;", " ")
          end

          # ---- GB type fields ----

          def gb_scope
            @gb_scope ||= begin
              scope = attr("scope")
              if scope.nil?
                prefix = attr("prefix")
                if prefix&.match?(%r{^[TQ]/})
                  prefix.start_with?("T/") ? "group" : "enterprise"
                else
                  "national"
                end
              else
                scope
              end
            end
          end

          def gb_prefix
            @gb_prefix ||= begin
              prefix = attr("prefix")
              if prefix
                value = prefix.dup
                value.gsub!(%r{/[TZ]$}, "")
                value.gsub!(%r{^[TQ]/([TZ]/)?}, "")
                value.gsub!(/^DB/, "") if gb_scope == "local"
                value
              else
                "GB"
              end
            end
          end

          def gb_mandate
            @gb_mandate ||= begin
              value = attr("mandate")
              if value
                value
              else
                prefix = gb_prefix
                if prefix.match?(%r{/T})
                  "recommended"
                elsif prefix.match?(%r{/Z})
                  "guidelines"
                else
                  "mandatory"
                end
              end
            end
          end

          def gb_topic
            attr("topic") || "basic"
          end

          def agency
            @agency ||= GbAgencies::Agencies.new(language, {}, "")
          end

          def gb_doctype
            return "drafting-explanation" if attr("doctype") == "drafting-explanation"

            type = attr("mandate") || "mandatory"
            return "standard" if type == "mandatory"
            return "recommendation" if type == "recommended"

            type
          end

          def gb_issuer
            @gb_issuer ||= begin
              issuer = contributor_default("issuer")
              value = if issuer == "GB"
                        agency.standard_agency1(gb_scope, gb_prefix, gb_mandate)
                      else
                        issuer
                      end
              value.nil? || value.empty? ? "GB" : value
            end
          end

          # ---- contributors ----

          def contributors
            list = []
            list.concat(author_contributors)
            list << organization_contributor("publisher",
                                             contributor_default("publisher"))
            list.concat(optional_contributor("authority"))
            list.concat(optional_contributor("proposer"))
            list << issuer_contributor
            insert_committee_contributor(list)
            list
          end

          def contributor_default(type)
            defaults = { "publisher" => "GB", "issuer" => "GB" }
            value = attr(type)
            return defaults[type] if (value.nil? || value.empty?) && defaults.key?(type)

            value
          end

          def author_contributors
            list = []
            person_authors.each do |name|
              person = B::Person.new(
                name: B::FullName.new(
                  surname: B::LocalizedString.new(content: name),
                ),
              )
              list << B::Contributor.new(
                role: [B::Contributor::Role.new(type: "author")],
                person: person,
              )
            end
            list.concat(optional_contributor("author-committee", role: "author"))
            idx = 2
            while attr("author-committee_#{idx}")
              list.concat(optional_contributor("author-committee_#{idx}",
                                               role: "author"))
              idx += 1
            end
            list
          end

          def person_authors
            value = attr("author")
            return [] if value.nil? || value.empty?

            value.split(/, ?/)
          end

          def issuer_contributor
            org = B::Organization.new(
              name: [localized_name(gb_issuer, nil)],
            )
            B::Contributor.new(
              role: [B::Contributor::Role.new(type: "issuer")],
              organization: org,
            )
          end

          def optional_contributor(type, role: type)
            value = attr(type)
            return [] if value.nil? || value.empty?

            [organization_contributor(role, value, type: type)]
          end

          def organization_contributor(role, value, type: role)
            names = organization_names(type, value)
            org = B::Organization.new(name: names)
            B::Contributor.new(
              role: [B::Contributor::Role.new(type: role)],
              organization: org,
            )
          end

          def organization_names(type, value)
            langs = %w(zh en).select { |lang| attr("#{type}-#{lang}") }
            names = []
            value.split(/, ?/).each do |name|
              if langs.any?
                names << localized_name(name, attr("language") || "zh")
              else
                names << localized_name(name, nil)
              end
            end
            langs.each do |lang|
              attr("#{type}-#{lang}").split(/, ?/).each do |name|
                names << localized_name(name, lang)
              end
            end
            names
          end

          def localized_name(content, language)
            B::TypedLocalizedString.new(content: content, language: language)
          end

          def insert_committee_contributor(list)
            entries = committee_contributors
            return if entries.empty?

            if list.empty?
              list.concat(entries)
            else
              list.insert(1, *entries)
            end
          end

          def committee_contributors
            specs = committees
            return [] if specs.empty?

            specs.group_by { |spec| spec[:type] }.map do |type, group|
              org = B::Organization.new(name: committee_names(group))
              role = B::Contributor::Role.new(type: "technical-committee",
                                              description: [])
              B::Contributor.new(role: [role], organization: org)
            end
          end

          def committee_spec(suffix)
            name = attr("technical-committee#{suffix}")
            return [] if name.nil? || name.empty?

            specs = [{
              type: attr("technical-committee-type#{suffix}"),
              language: nil,
              content: name,
            }]
            %w(zh en).each do |lang|
              value = attr("technical-committee#{suffix}-#{lang}")
              next if value.nil? || value.empty?

              specs << {
                type: attr("technical-committee-type#{suffix}"),
                language: lang,
                content: value,
              }
            end
            specs
          end

          def committees
            specs = committee_spec("")
            index = 2
            while attr("technical-committee_#{index}")
              specs.concat(committee_spec("_#{index}"))
              index += 1
            end
            specs
          end

          def committee_names(specs)
            lang = language
            tagged = specs.any? { |spec| spec[:language] }
            specs.map do |spec|
              name_lang = spec[:language] || (tagged ? lang : nil)
              localized_name(spec[:content], name_lang)
            end
          end

          # ---- status, copyright, edition ----

          def status
            stage = attr("status") || attr("docstage") || "published"
            substage = attr("docsubstage") || attr("substage")
            iteration = attr("iteration")
            B::Status.new(
              stage: B::Status::Stage.new(
                content: stage,
                abbreviation: attr("docstage-abbrev"),
              ),
              substage: substage && B::Status::Stage.new(content: substage),
              iteration: iteration,
            )
          end

          def copyright
            owner = B::ContributionInfo.new(
              organization: B::Organization.new(
                name: [localized_name(gb_issuer, nil)],
              ),
            )
            [B::Copyright.new(
              from: (attr("copyright-year") || Date.today.year).to_s,
              owner: [owner],
            )]
          end

          # ---- relations ----

          def relations
            list = []
            list << equivalence_relation if attr("iso-standard")
            list << obsoletes_relation if attr("obsoletes")
            list
          end

          def equivalence_relation
            code, title = split_relation(attr("iso-standard"))
            relation("adoptedFrom", code, title,
                     attr("equivalence") || "equivalent")
          end

          def obsoletes_relation
            code, title = split_relation(attr("obsoletes"))
            relation("obsoletes", code, title, nil)
          end

          def split_relation(value)
            match = /^(?<code>[^,]+),?(?<title>.*)$/.match(value)
            title = match[:title].to_s
            title = "[not supplied]" if title.empty?
            [match[:code], title]
          end

          def relation(type, code, title, description)
            bibitem = B::ItemBase.new(
              title: [B::Title.new(content: title)],
              docidentifier: [B::Docidentifier.new(content: code)],
            )
            attrs = { type: type, bibitem: bibitem }
            attrs[:description] = B::LocalizedMarkedUpString.new(content: description) if description
            B::Relation.new(**attrs)
          end

          # ---- extension ----

          def extension
            ::Metanorma::Gb::Document::Bibdata::Ext.new(
              doctype: GB::Doctype.new(content: gb_doctype),
              ics: ics_entries,
              structuredidentifier: structured_identifier,
              stagename: gb_stagename,
              gbtype: GB::GbType.new(
                scope: gb_scope, prefix: gb_prefix,
                mandate: gb_mandate, topic: gb_topic
              ),
              ccs: ccs_entries,
              plannumber: attr("library-plan"),
              gbcommittee: gbcommittee_entries,
              security_classification: attr("security-classification"),
              draft_category: draft_category,
            )
          end

          def gb_stagename
            name = @converter.stage_name(get_stage, get_substage)
            return nil if name.nil? || name.empty?

            GB::StageName.new(content: name)
          rescue StandardError
            nil
          end

          def get_stage
            value = attr("status")
            value = attr("docstage") if value.nil? || value.empty?
            value.nil? || value.empty? ? "60" : value
          end

          def get_substage
            value = attr("docsubstage")
            value = attr("substage") if value.nil? || value.empty?
            value.nil? || value.empty? ? (get_stage == "60" ? "60" : "00") : value
          end

          def structured_identifier
            number = attr("docnumber")
            number = clean_identifier(number.to_s) unless number.nil? || number.empty?
            part = attr("partnumber")
            project_number = GB::ProjectNumber.new(
              content: number,
              part: blank_to_nil(part)&.to_i,
            )
            GB::StructuredIdentifier.new(project_number: project_number)
          end

          def blank_to_nil(value)
            value.nil? || value.empty? ? nil : value
          end

          def ccs_entries
            Array(split_csv(attr("library-ccs"))).map do |code|
              ::Metanorma::Gb::Document::Bibdata::Ccs.new(code: code)
            end
          end

          def gbcommittee_entries
            committees.map do |spec|
              ::Metanorma::Gb::Document::Bibdata::Committee.new(
                type: spec[:type], language: spec[:language],
                content: spec[:content],
              )
            end
          end

          def draft_category
            value = attr("draft-category")
            return nil if value.nil? || value.empty?

            DRAFT_CATEGORIES[value.strip.downcase] || value.strip.downcase
          end
        end
      end
    end
  end
end
