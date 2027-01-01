# frozen_string_literal: true

require "gb_agencies"
require "moxml"
require "yaml"

module Metanorma
  module Gb
    module Html
      # GB documents render iso-style; the GB root uses the ISO
      # section classes the parent renderer already registers — only
      # the root itself needs dispatch (exact-class, OGC pattern).
      class Renderer < Metanorma::Iso::Html::Renderer
        # --- Flavor theme wiring ---

        # Per-class flavor theme dir (the iso#1929 convention): this
        # subclass declares its own gem's dir — subclasses do not
        # inherit ISO's.
        @theme_dir = THEME_DIR

        class << self
          attr_accessor :theme_dir
        end

        # The flavor's own theme dir, loaded through the same
        # Theme.from_theme_dir path the harness's theme_override seam
        # uses (BaseRenderer#load_theme_override): GB rendering reads
        # this gem's theme.yaml directly and never falls back to the
        # engine's data/themes copies. An explicit `theme:` passed to
        # Generator.generate still wins.
        def resolve_theme
          return load_theme_override(@theme_override) if @theme_override

          if (dir = self.class.theme_dir)
            Metanorma::Html::Theme.from_theme_dir(dir)
          else
            Metanorma::Html::Theme.load(flavor_name)
          end
        end

        # The reader-chrome labels (CHROME_I18N_KEYS) come from the GB
        # label table for the document's own language, which the model's
        # bibdata carries — the compile options carry no language.
        def build_i18n(i18nyaml, script)
          super(i18nyaml || Metanorma::Gb::Html.i18n_yaml(language), script)
        end

        register_render "Metanorma::Gb::Document::Root", :render_document

        def render_title(section, level)
          return super unless untitled_clause?(section)

          title = safe_attr(section, :fmt_title)
          return nil unless title

          render_liquid("_inline_span.html.liquid",
                        attrs: ' class="inline-header"',
                        content: "<b>#{render_mixed_inline(title)}</b> ")
        end

        def render_clause(clause, level: 1, **opts)
          html = super
          return html unless untitled_clause?(clause)

          fragment = Moxml.new(:leptris).parse_html_fragment(html)
          div = fragment.children.first
          number = div&.at("./span[@class='inline-header']")
          paragraph = number&.next_element
          if paragraph&.name == "p"
            number.remove
            paragraph.children = [number, *paragraph.children]
          end
          fragment.to_html
        end

        def untitled_clause?(section)
          section.is_a?(Metanorma::Iso::Document::Sections::IsoClauseSection) &&
            Array(safe_attr(section, :title)).empty? &&
            (safe_attr(section, :untitled) == true ||
              safe_attr(section, :inline_header) == true)
        end

        EQUIVALENCE = {
          "identical" => "IDT",
          "equivalent" => "MOD",
          "nonequivalent" => "NEQ",
        }.freeze

        # --- Cover page ---

        # The cover follows the SAC standard templates (SET 2025): the
        # ICS and CCS numbers, the class of standard, the document
        # number, the replaced documents, the title in Chinese with its
        # English equivalent, the relation to an international standard,
        # the draft category and completion date of a draft, the issue
        # and implementation dates, and the issuing body.
        # The front-matter slot renders the theme's cover template with
        # the generic assigns; the GB cover vocabulary rides on top.
        # The header band prefixes the document number with the standard's
        # class — 中华人民共和国国家标准 for national standards,
        # 中华人民共和国密码行业标准 for sector (GM/T) standards — like the
        # cover, rather than a fixed publisher name.
        def flavor_publisher_name
          bibdata = @document&.bibdata or return super

          lang = cover_language(bibdata)
          scope, prefix, mandate = cover_gbtype(bibdata)
          GbAgencies::Agencies.new(lang, cover_labels(lang),
                                   cover_issuer(bibdata))
            .standard_class(scope, prefix, mandate) || super
        end

        def front_matter_assigns(doc)
          bibdata = doc.bibdata
          super.merge(bibdata ? cover_assigns(bibdata) : {})
            .merge("print_header_id" => print_header_id(bibdata))
        end

        def render_coverpage(doc)
          bibdata = doc.bibdata
          return "" unless bibdata

          assigns = cover_assigns(bibdata)
            .merge("print_header_id" => print_header_id(bibdata))
          render_liquid("cover.html.liquid", assigns)
        end

        def cover_assigns(bibdata)
          lang = cover_language(bibdata)
          labels = cover_labels(lang)
          if Array(safe_attr(cover_ext(bibdata), :doctype_element))
              .any? { |doctype| doctype.value == "drafting-explanation" }
            return drafting_explanation_assigns(bibdata, lang, labels)
          end

          chinese = lang == "zh"
          {
            **cover_library_assigns(bibdata, lang, labels),
            **cover_title_assigns(bibdata, lang, chinese),
            **cover_relation_assigns(bibdata, chinese),
            **cover_draft_assigns(bibdata, lang, labels),
            **cover_date_assigns(bibdata, labels),
          }
        end

        def drafting_explanation_assigns(bibdata, lang, labels)
          pattern = labels.fetch("drafting_explanation_title")
          {
            "drafting_explanation" => true,
            "main_title" => ::Liquid::Template.parse(pattern)
              .render("var1" => cover_title(bibdata, lang)),
            "doc_id" => cover_doc_id(bibdata),
            "draft_category" => cover_draft_category(bibdata, labels),
            "open_paren" => lang == "zh" ? "（" : "(",
            "close_paren" => lang == "zh" ? "）" : ")",
          }
        end

        def cover_relation_assigns(bibdata, chinese)
          paren = chinese ? %w(（ ）) : %w(( ))
          {
            "open_paren" => paren.first,
            "close_paren" => paren.last,
            "iso_relation" => cover_iso_relation(bibdata, chinese),
          }
        end

        def cover_library_assigns(bibdata, lang, labels)
          {
            **cover_agency_assigns(bibdata, lang, labels),
            "ics" => cover_ics(bibdata),
            "ccs" => cover_ccs(bibdata),
            "doc_id" => cover_doc_id(bibdata),
            "supersedes_label" => labels["supercedes_lbl"],
            "supersedes" => cover_supersedes(bibdata),
            "security_line" => cover_security_line(bibdata, lang, labels),
          }
        end

        # The 密级 of a classified standard, as the document states it
        def cover_security_line(bibdata, lang, labels)
          sc = cover_date_text(
            safe_attr(cover_ext(bibdata), :security_classification),
          )
          return nil if sc.to_s.empty?

          "#{labels['security_lbl']}#{lang == 'zh' ? '：' : ': '}#{sc}"
        end

        # The class of the standard (its 称谓) and its issuing body: the
        # body the document names, else the bodies its scope names
        def cover_agency_assigns(bibdata, lang, labels)
          scope, prefix, mandate = cover_gbtype(bibdata)
          issuer = cover_issuer(bibdata)
          agencies = GbAgencies::Agencies.new(lang, labels, issuer)
          {
            "standard_class" => agencies.standard_class(scope, prefix, mandate),
            "issuer" => issuer ||
              Array(agencies.standard_agency(scope, prefix, mandate)).join(" "),
          }
        end

        def cover_title_assigns(bibdata, lang, chinese)
          other = chinese ? "en" : "zh"
          {
            "main_title" => cover_title(bibdata, lang),
            "other_title" => cover_title(bibdata, other),
          }
        end

        def distinct_stage_name(stage, category)
          name = Array(stage&.value).join.strip
          name unless name.empty? || name == category
        end

        # Presentation XML can omit the translation or repeat the category.
        # At Chinese stage 30 even ext/stagename describes the comment period.
        def cover_stage_name(bibdata, lang, category)
          stages = Array(safe_attr(safe_attr(bibdata, :status), :stage))
          stage = stages.find { |s| safe_attr(s, :language) == lang }
          name = distinct_stage_name(stage, category)
          return name if name
          return "委员会草案" if lang == "zh" && cover_stage_code(bibdata) == "30"

          extension = safe_attr(cover_ext(bibdata), :stagename)
          distinct_stage_name(extension, category)
        end

        def cover_draft_assigns(bibdata, lang, labels)
          return {} unless cover_draft_stage?(bibdata)

          category = cover_draft_category(bibdata, labels)
          {
            "stage_name" => cover_stage_name(bibdata, lang, category),
            "draft_category" => category,
            "completion_label" => labels["completion_date"],
            "completion_date" => cover_date(bibdata, %w[created updated]),
          }
        end

        def cover_date_assigns(bibdata, labels)
          {
            "published_date" => cover_date(bibdata, %w[published issued]),
            "published_label" => labels["publicationdate_lbl"],
            "implemented_date" =>
              cover_date(bibdata, %w[implemented implementation]),
            "implemented_label" => labels["implementationdate_lbl"],
          }
        end

        def cover_language(bibdata)
          values = Array(safe_attr(bibdata, :language)).filter_map do |l|
            value = cover_date_text(safe_attr(l, :value))
            value unless value.to_s.empty?
          end
          values.first || "zh"
        end

        # The GB labels of the document language, from the same i18n
        # files the legacy renderer reads
        def cover_labels(lang)
          file = lang == "zh" ? "i18n-zh-Hans.yaml" : "i18n-en.yaml"
          dir = File.join(__dir__, "../../../isodoc/gb")
          YAML.load_file(File.join(dir, file))
        end

        def cover_ext(bibdata)
          safe_attr(bibdata, :ext)
        end

        def cover_ics(bibdata)
          Array(safe_attr(cover_ext(bibdata), :ics)).filter_map do |ics|
            code = cover_date_text(safe_attr(ics, :code))
            code unless code.to_s.empty?
          end.join(", ")
        end

        def cover_ccs(bibdata)
          Array(safe_attr(cover_ext(bibdata), :ccs)).join(", ")
        end

        # The kind of standard: its scope, prefix and mandate
        def cover_gbtype(bibdata)
          gbtype = safe_attr(cover_ext(bibdata), :gbtype)
          [
            cover_date_text(safe_attr(gbtype, :gbscope)) || "national",
            cover_date_text(safe_attr(gbtype, :gbprefix)) || "GB",
            cover_date_text(safe_attr(gbtype, :gbmandate)) || "mandatory",
          ]
        end

        def cover_doc_id(bibdata)
          ids = Array(safe_attr(bibdata, :doc_identifier))
          id = ids.find { |d| safe_attr(d, :type) == "gb" } || ids.first
          cover_date_text(safe_attr(id, :value))
        end

        def print_header_id(bibdata)
          identifier = cover_doc_id(bibdata)
          return identifier if identifier.to_s.empty?
          return identifier if /—[0-9]{4}\z/.match?(identifier.strip)

          copyright = Array(safe_attr(bibdata, :copyright)).first
          year = cover_date_text(safe_attr(copyright, :from))
          year.to_s.empty? ? identifier : "#{identifier}—#{year}"
        end

        def cover_supersedes(bibdata)
          cover_relation_bibitems(bibdata, %w[obsoletes]).filter_map do |bib|
            cover_bibitem_code(bib)
          end
        end

        def cover_iso_relation(bibdata, chinese)
          relation = Array(safe_attr(bibdata, :relation)).find do |r|
            next false unless safe_attr(r, :type) == "adoptedFrom"

            EQUIVALENCE.key?(cover_relation_description(r))
          end
          code = relation && cover_bibitem_code(safe_attr(relation, :bibitem))
          return nil unless code

          separator = chinese ? "，" : ", "
          equivalence = EQUIVALENCE[cover_relation_description(relation)]
          "#{code}#{separator}#{equivalence}"
        end

        def cover_relation_bibitems(bibdata, types)
          Array(safe_attr(bibdata, :relation)).select do |r|
            types.include?(safe_attr(r, :type))
          end.filter_map { |r| safe_attr(r, :bibitem) }
        end

        # The document number a related bibitem cites: its first plain
        # docidentifier (the biblio-tag duplicate carries a scope)
        def cover_bibitem_code(bibitem)
          id = Array(safe_attr(bibitem, :docidentifier)).find do |d|
            safe_attr(d, :scope).nil? &&
              safe_attr(d, :type).to_s != "metanorma-ordinal"
          end
          code = cover_date_text(safe_attr(id, :value)) ||
            cover_date_text(safe_attr(id, :id))
          code.to_s.empty? ? nil : code
        end

        def cover_relation_description(relation)
          Array(safe_attr(relation, :description)).filter_map do |d|
            value = cover_date_text(d)
            value unless value.to_s.empty?
          end.first
        end

        # The presentation phase letter-spaces CJK titles for the legacy
        # cover; the title reads unspaced here
        def cover_title(bibdata, lang)
          title = bibdata.title_for(lang)
          text = title&.to_s&.gsub(/(?<=\p{Han})\u3000(?=\p{Han})/, "")
          text.nil? || text.strip.empty? ? nil : text
        end

        # The 文稿类别 of the draft stage
        # The 文稿类别: the one the document names, else the one its
        # stage implies
        def cover_draft_category(bibdata, labels)
          named = cover_date_text(
            safe_attr(cover_ext(bibdata), :draft_category),
          )
          key = named unless named.to_s.empty?
          key ||= labels["stage_categories"]&.[](cover_stage_code(bibdata))
          labels["draft_categories"]&.[](key)
        end

        # The numeric stage decides the category ("30" → 征求意见稿)
        def cover_stage_code(bibdata)
          stages = Array(safe_attr(safe_attr(bibdata, :status), :stage))
          values = stages.map { |s| Array(s.value).join.strip }
          values.find { |val| /\A\d/.match?(val) }
        end

        def cover_date(bibdata, types)
          Array(safe_attr(bibdata, :date)).each do |d|
            type = cover_date_text(safe_attr(d, :type))
            next unless types.include?(type)

            on = cover_date_text(safe_attr(d, :on)) ||
              cover_date_text(safe_attr(d, :from))
            return on if on
          end
          nil
        end

        # The issuing body named in the document (the contributor
        # holding the issuer role), in the document language where the
        # organization names itself in several
        def cover_issuer(bibdata)
          contributor = cover_role_contributor(bibdata, "issuer")
          names = cover_org_names(contributor)
          language = cover_language(bibdata)
          named = names.find { |lang, _| lang == language } || names.first
          named&.last
        end

        def cover_role_contributor(bibdata, role_type)
          Array(safe_attr(bibdata, :contributor)).find do |c|
            Array(safe_attr(c, :role)).any? { |r| gb_role_type(r) == role_type }
          end
        end

        def cover_org_names(contributor)
          org = safe_attr(contributor, :organization)
          Array(safe_attr(org, :name)).filter_map do |name|
            text = Array(safe_attr(name, :content)).join.strip
            [safe_attr(name, :language), text] unless text.empty?
          end
        end

        def gb_role_type(role)
          return role if role.is_a?(String)

          type = safe_attr(role, :type) || safe_attr(role, :type_attr)
          return type if type.is_a?(String)
          return Array(type.value).join.strip if type.respond_to?(:value)

          nil
        end
      end
    end
  end
end
