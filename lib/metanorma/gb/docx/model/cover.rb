# frozen_string_literal: true

module Metanorma
  module Gb
    module Docx
      module Model
        # Read the cover from the same typed bibdata as the GB document.
        class Cover < Metanorma::Gb::Document::Metadata::GbBibliographicItem
          LEVELS = {
            "identical" => :idt, "equivalent" => :mod, "nonequivalent" => :neq
          }.freeze

          def ics
            Array(ext&.ics).filter_map(&:code)
          end

          def ccs
            Array(ext&.ccs)
          end

          def docidentifier
            doc_identifier.find { |id| id.type == "gb" }&.value
          end

          def title_zh
            title_for("zh")&.to_s
          end

          def title_en
            title_for("en")&.to_s
          end

          def conformity_level
            description = adoption&.description&.first
            LEVELS[description.value.join.strip] if description
          end

          def conformity_source
            related_identifier(adoption&.bibitem)
          end

          def supersedes
            replacements.filter_map { |rel| related_identifier(rel.bibitem) }
          end

          def partly_supersedes?
            replacements.any? { |entry| entry.bib_locality.any? }
          end

          def issuer
            names = contributor.filter_map do |entry|
              next unless entry.role.any? { |role| role.type == "issuer" }

              issuer_name(entry.organization)
            end
            names.join(" ") unless names.empty?
          end

          def issue_date
            date_for(%w[published issued])
          end

          def implementation_date
            date_for(%w[implemented implementation])
          end

          def stage
            stages = Array(status&.stage)
            code = stages.find { |entry| entry.language.to_s.empty? }
            code&.value&.join
          end

          def draft_category
            ext&.draft_category
          end

          private

          def adoption
            relation.find { |entry| entry.type == "adoptedFrom" }
          end

          def replacements
            relation.select { |entry| entry.type == "obsoletes" }
          end

          # Presentation XML also supplies a formatted biblio-tag copy.
          def related_identifier(bibitem)
            bibitem&.docidentifier&.find do |id|
              id.scope.to_s.empty? && id.type != "metanorma-ordinal"
            end&.id
          end

          def document_language
            current = language.find { |lang| lang.current.to_s == "true" }
            (current || language.first)&.value || "zh"
          end

          def issuer_name(organization)
            names = Array(organization&.name)
            return if names.empty?

            lang = document_language
            name = names.find { |item| Array(item.language).include?(lang) }
            Array((name || names.first).content).join.strip
          end

          def date_for(types)
            entry = date.find { |item| types.include?(item.type) }
            (entry.on || entry.from)&.content if entry
          end
        end
      end
    end
  end
end
