require_relative "init"
require "isodoc"

module IsoDoc
  module Gb
    class PresentationXMLConvert < IsoDoc::Iso::PresentationXMLConvert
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

          node = Nokogiri::XML::Node.new(name, docxml)
          node.content = value
          container.add_child(node)
        end
      end
    end
  end
end
