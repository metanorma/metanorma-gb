require_relative "init"
require "metanorma/presentation"

module Metanorma
  module Gb
    module Presentation
    class XMLConvert < Metanorma::Iso::Presentation::XMLConvert

      def presentation_xml_converter
        self.class.new(language: @lang, script: @script)
      end
      def bibdata_i18n_stage(bib, stage, type, lang: @lang, i18n: @i18n)
        return super unless lang == "zh" && stage

        labels = i18n.get
        category = bib.at(ns("./ext/draftcategory"))&.text ||
          labels.dig("stage_categories", stage.text)
        label = labels.dig("draft_categories", category)
        return super unless label

        tag_translate(stage, lang, label)
      end

      def metadata(docxml)
        super
        # A language-only bibdata block has no standard cover to describe.
        return unless docxml.at(ns("//bibdata[@type='standard']"))

        write_cover_metadata(docxml)
      end

      def counter_init
        @counter = Metanorma::Gb::Presentation::Counter.new(0, {})
      end

      # GB/T 1.1—2020: unordered levels are ——, no marker, ●
      def ul_label_list(_elem)
        ["&#x2014;&#x2014;", "", "&#x25cf;"]
      end

      # GB/T 1.1—2020: third-level ordered items are (1), not 1)
      def ol_label_template(elem)
        ret = super
        if list_nesting_depth(elem) == 3
          ret[:arabic] = '<span class="fmt-label-delim">(</span>%' \
                         '<span class="fmt-label-delim">)</span>'
        end
        ret
      end

      def example1(f)
        n = @xrefs.get[f["id"]]
        lbl = (n.nil? || n[:label].nil? || n[:label].empty?) ? @i18n.example :
          l10n("#{@i18n.example} #{n[:label]}")
        prefix_name(f, { caption: "&nbsp;&mdash; " }, l10n(lbl + ":"), "name")
      end

      # annex1 title prefixing is inherited: the isodoc annex1 now emits
      # the fmt-title markup itself

      # GB/T 1.1—2020 sets the figure number and title apart with an
      # ideographic space, not the ISO em dash; a subfigure follows its
      # figure letter without a space (图1a).
      def subfigure_delim
        ""
      end

      def figure_delim(_elem)
        "　"
      end

      # GB/T 1.1—2020 sets the English term on its own line under the
      # Chinese term; designations in different languages are never
      # merged onto one line (the language sits on the preferred
      # element, the expression itself carries none).
      def merge_preferred_eligible?(first, second)
        orig_first, orig_second, = merge_preferred_eligible_prep(first, second)
        designation_language(orig_first) == designation_language(orig_second) and super
      end

      def designation_language(preferred)
        preferred["language"] || preferred.at(ns("./expression"))&.[]("language")
      end

      # GB/T 1.1—2020 sets the source straight after the colon:
      # ［来源：GB/T 1.1—2020，3.1］
      def termsource_label(elem, sources)
        return super unless @lang == "zh"

        elem.replace(l10n("[#{@i18n.source}:#{esc sources}]"))
      end

      # The relaton-gb "Chinese Standard" identifier type names the
      # document series, not a publisher prefix to print before it.
      def omit_docid_prefix(prefix)
        super || prefix == "Chinese Standard"
      end

      # Unfetched references need not have type="standard". Cite their
      # identifier in term sources, rather than the short bibliography text.
      def fmt_origin_cite_full?(elem)
        gb_source_identifier(elem) ? false : super
      end

      def anchor_linkend(node, linkend)
        if node.name == "fmt-origin" && !node["style"] &&
            (identifier = gb_source_identifier(node))
          return docid_l10n(identifier)
        end

        super
      end

      def insert_biblio_callout(elem)
        origin = source_semx(elem)
        return if origin && gb_source_identifier(origin)

        super
      end

      def gb_source_identifier(origin)
        return unless @lang == "zh"

        bib = @bibitem_lookup[origin["bibitemid"]] or return
        identifier = bib.xpath(ns("./docidentifier"))
          .map(&:text).find do |id|
            /\A#{Metanorma::Gb::Converter::GBCODE}[\s\u00a0]+\d/.match?(id)
          end
        identifier&.sub(/-(\d{4})\z/, '—\1')
      end

      # GB/T 1.1—2020 sets the identifier and the title of a reference
      # apart with an ideographic space, never a comma.
      def norm_ref_entry_code(_ordinal, ids, _standard, datefn, _bib)
        ret = esc((ids[:ordinal] || ids[:content] || ids[:metanorma] ||
                   ids[:sdo]).to_s)
        (ids[:ordinal] || ids[:metanorma]) && ids[:sdo] and
          ret += "　#{esc ids[:sdo]}"
        ret += datefn
        ret.empty? and return ret
        ids[:sdo] and ret += "　"
        ret.gsub(/[　 ]/, "").empty? and return ""
        "#{ret} "
      end

      def biblio_ref_entry_code(ordinal, ids, _standard, datefn, _bib)
        ret = esc(ids[:ordinal]) || esc(ids[:content]) ||
          esc(ids[:metanorma]) || "[#{esc ordinal.to_s}]"
        ret = prefix_bracketed_ref("#{ret}#{datefn}")
        if ids[:sdo] && !ids[:sdo].empty?
          ret += "#{esc ids[:sdo]}　"
        end
        ret
      end

      include Init

      private

      def write_cover_metadata(docxml)
        container = presmeta_insert_pt(docxml)
        fields = @meta.cover_fields(docxml)
        if @meta.drafting_explanation?(docxml)
          fields["gb-drafting-explanation-title"] =
            HTMLEntities.new.decode(@meta.drafting_explanation_title(docxml))
        end
        fields.each do |name, value|
          container.xpath(ns("./#{name}")).remove
          next if value.nil? || value.empty?

          node = docxml.create_element(name)
          node.content = value
          container.add_child(node)
        end
      end
    end
  end
end
end
