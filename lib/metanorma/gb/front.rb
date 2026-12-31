require_relative "front_id"

module Metanorma
  module Gb
    class Converter < Iso::Converter
      def doctype(node)
        if node.attr("doctype") == "drafting-explanation"
          return "drafting-explanation"
        end

        type = node.attr("mandate") || "mandatory"
        type = "standard" if type == "mandatory"
        type = "recommendation" if type == "recommended"
        type
      end

      def metadata_author_personal(node, xml)
        author = node.attr("author") || return
        author.split(/, ?/).each do |author|
          xml.contributor do |c|
            c.role **{ type: "author" }
            c.person do |p|
              p.name do |n|
                n.surname author
              end
            end
          end
        end
      end

      def metadata_contributor1(node, xml, type, role, default: "GB")
        contrib = node.attr(type) || default or return
        attrs = contributor_name_attrs(node, type)
        contrib.split(/, ?/).each do |c|
          xml.contributor do |x|
            x.role **{ type: role }
            x.organization do |a|
              a.name **attrs do |n|
                n << c
              end
              metadata_contributor_translations(node, type, a)
            end
          end
        end
      end

      # A suffixless organisation attribute is the document's declared
      # language. When other-language variants sit beside it, tag the plain
      # name accordingly, so the language-tagged names are unambiguous.
      def contributor_name_attrs(node, type)
        return {} unless contributor_langs(type, node).any?

        attr_code(language: node.attr("language") || "zh")
      end

      def contributor_langs(type, node)
        %w(zh en).select { |lang| node.attr("#{type}-#{lang}") }
      end

      # Language-tagged variants of an organisation attribute:
      # :proposer: 国家密码管理局 with :proposer-en: State Cryptography
      # Administration adds <name language="en"> beside the plain name;
      # drafting_name renders the document-language name.
      def metadata_contributor_translations(node, type, org)
        contributor_langs(type, node).each do |lang|
          node.attr("#{type}-#{lang}").split(/, ?/).each do |value|
            org.name **attr_code(language: lang) do |n|
              n << value
            end
          end
        end
      end

      def metadata_copyright(node, xml)
        from = node.attr("copyright-year") || Date.today.year
        xml.copyright do |c|
          c.from from
          c.owner do |owner|
            owner.organization do |o|
              o.name "GB"
            end
          end
        end
      end

      def metadata_committee(node, xml)
        return unless node.attr("technical-committee")
        technical_committee(node, xml, node.attr("technical-committee"),
                            node.attr("technical-committee-type"), "")
        i = 2
        while node.attr("technical-committee_#{i}") do
          technical_committee(node, xml,
                              node.attr("technical-committee_#{i}"),
                              node.attr("technical-committee-type_#{i}"),
                              "_#{i}")
          i += 1
        end
      end

      def technical_committee(node, xml, name, type, suffix)
        attrs = { type: type }
        xml.gbcommittee **attr_code(attrs) do |a|
          a << name
        end
        %w(zh en).each do |lang|
          value = node.attr("technical-committee#{suffix}-#{lang}") or next
          xml.gbcommittee **attr_code(attrs.merge(language: lang)) do |a|
            a << value
          end
        end
      end

      def metadata_equivalence(node, xml)
        isostd = node.attr("iso-standard") || return
        type = node.attr("equivalence") || "equivalent"
        m = /^(?<code>[^,]+),?(?<title>.*)$/.match isostd
        title = m[:title].empty? ? "[not supplied]" : m[:title]
        xml.relation **{ type: "adoptedFrom" } do |r|
          r.description type
          r.bibitem do |b|
            b.title { |t| t << title }
            b.docidentifier m[:code]
          end
        end
      end

      def metadata_relations(node, xml)
        metadata_equivalence(node, xml)
        metadata_obsoletes(node, xml)
      end

      def metadata_obsoletes(node, xml)
        std = node.attr("obsoletes") || return
        m = /^(?<code>[^,]+),?(?<title>.*)$/.match std
        title = m[:title].empty? ? "[not supplied]" : m[:title]
        xml.relation **{ type: "obsoletes" } do |r|
          r.bibitem do |b|
            b.title { |t| t << title }
            b.docidentifier m[:code]
          end
          r.bpart node.attr("obsoletes-parts") if node.attr("obsoletes-parts")
        end
      end

      def get_scope(node)
        if (scope = node.attr("scope"))
          return scope
        end

        scope = if %r{^[TQ]/}.match node.attr("prefix")
                  m = node.attr("prefix").split(%{/})
                  if m[0] == "T" then Scopes::GROUP
                  else m[0] == "Q" ? Scopes::ENTERPRISE : nil
                  end
                end
        return scope unless scope.nil?
        @log.add(:GB_1, nil)
        "national"
      end

      def get_prefix(node)
        scope = get_scope(node)
        if prefix = node.attr("prefix")
          prefix.gsub!(%r{/[TZ]$}, "")
          prefix.gsub!(%r{^[TQ]/([TZ]/)?}, "")
          prefix.gsub!(/^DB/, "") if scope == "local"
        else
          prefix = "GB"
          scope = "national"
          @log.add(:GB_2, nil)
        end
        [scope, prefix]
      end

      def get_mandate(node)
        node.attr("mandate") and return node.attr("mandate")
        p = node.attr("prefix")
        mandate = %r{/T}.match(p) ? "recommended" :
          %r{/Z}.match(p) ? "guidelines" : nil
        if mandate.nil?
          mandate = "mandatory"
          @log.add(:GB_3, nil)
        end
        mandate
      end

      def get_topic(node)
        node.attr("topic") and return node.attr("topic")
        @log.add(:GB_4, nil)
        "basic"
      end

      def metadata_gbtype(node, xml)
        xml.gbtype do |t|
          scope, prefix = get_prefix(node)
          t.gbscope { |s| s << scope }
          t.gbprefix { |p| p << prefix }
          t.gbmandate { |m| m << get_mandate(node) }
          t.gbtopic { |t| t << get_topic(node) }
        end
      end

      def metadata_gblibraryids(node, xml)
        ccs = node.attr("library-ccs")
        ccs and ccs.split(/, ?/).each do |l|
          xml.ccs { |c| c << l }
        end
        l = node.attr("library-plan")
        l && xml.plannumber { |plan| plan << l }
        sc = node.attr("security-classification")
        sc && xml.send(:"security-classification") { |s| s << sc }
        dc = node.attr("draft-category")
        dc && xml.draftcategory { |d| d << draft_category_key(dc) }
      end

      # The 文稿类别 keywords, as the SAC template's 草案版次选择 lists
      # them (Chinese and English spellings both accepted)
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

      def draft_category_key(value)
        text = value.strip.downcase
        DRAFT_CATEGORIES[text] || text
      end

      def metadata_author(node, xml)
        metadata_author_personal(node, xml)
        metadata_contributor1(node, xml, "author-committee", "author",
                              default: nil)
        i = 2
        while node.attr("author-committee_#{i}") do
          metadata_contributor1(node, xml, "author-committee_#{i}", "author",
                                default: nil)
          i += 1
        end
      end

      def metadata_publisher(node, xml)
        metadata_contributor1(node, xml, "publisher", "publisher")
        metadata_contributor1(node, xml, "authority", "authority",
                              default: nil)
        metadata_contributor1(node, xml, "proposer", "proposer",
                              default: nil)
        metadata_contributor1(node, xml, "issuer", "issuer")
      end

      def metadata_language(node, xml)
        xml.language (node.attr("language") || "zh")
      end

      def metadata_script(node, xml)
        xml.script (node.attr("script") || "Hans")
      end

      # ISO's status output pubid-parses the docnumber, which is not an
      # ISO identifier for GB; use the plain standoc status block (GB's
      # stagename is written by metadata_ext).
      def metadata_status(node, xml)
        xml.status do |s|
          add_noko_elem(s, "stage",
                        node.attr("status") || node.attr("docstage") ||
                        "published", abbreviation: node.attr("docstage-abbrev"))
          add_noko_elem(s, "substage", node.attr("docsubstage") ||
                        node.attr("substage"))
          add_noko_elem(s, "iteration", node.attr("iteration"))
        end
      end

      def metadata_ext(node, xml)
        metadata_doctype(node, xml)
        metadata_committee(node, xml)
        metadata_ics(node, xml)
        structured_id(node, xml)
        xml.stagename stage_name(get_stage(node), get_substage(node))
        metadata_gbtype(node, xml)
        metadata_gblibraryids(node, xml)
      end

      def title_full(node, lang, t, at)
        title = node.attr("title-main-#{lang}")
        intro = node.attr("title-intro-#{lang}")
        part = node.attr("title-part-#{lang}")
        title = "#{intro} -- #{title}" if intro
        title = "#{title} -- #{part}" if part
        t.title **attr_code(at.merge(type: "main")) do |t1|
          t1 << Metanorma::Document::Builder::Source::AsciiDoc::Replacements
            .apply(title)
        end
      end

      def title_intro(node, lang, t, at)
        node.attr("title-intro-#{lang}") and
          t.title **attr_code(at.merge(type: "title-intro")) do |t1|
          t1 << Metanorma::Document::Builder::Source::AsciiDoc::Replacements
            .apply(node.attr("title-intro-#{lang}"))
        end
      end

      def title_main(node, lang, t, at)
        t.title **attr_code(at.merge(type: "title-main")) do |t1|
          t1 << Metanorma::Document::Builder::Source::AsciiDoc::Replacements
            .apply(node.attr("title-main-#{lang}"))
        end
      end

      def title_part(node, lang, t, at)
        node.attr("title-part-#{lang}") and
          t.title **attr_code(at.merge(type: "title-part")) do |t1|
          t1 << Metanorma::Document::Builder::Source::AsciiDoc::Replacements
            .apply(node.attr("title-part-#{lang}"))
        end
      end

      def title(node, xml)
        ["en", "zh"].each do |lang|
          at = { language: lang, format: "plain" }
          title_full(node, lang, xml, at)
          title_intro(node, lang, xml, at)
          title_main(node, lang, xml, at)
          title_part(node, lang, xml, at)
        end
      end
    end
  end
end
