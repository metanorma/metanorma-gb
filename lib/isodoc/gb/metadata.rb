require "isodoc"
require "rhoella"
require "htmlentities"
require "metanorma-iso"

module IsoDoc
  module Gb
    # A {Converter} implementation that generates GB output, and a document
    # schema encapsulation of the document for validation
    class Metadata < IsoDoc::Iso::Metadata
      def initialize(lang, script, locale, i18n)
        super
        set(:docmaintitlezh, "")
        set(:docsubtitlezh, "XXXX")
        set(:docparttitlezh, "")
        set(:docmaintitleen, "")
        set(:docsubtitleen, "XXXX")
        set(:docparttitleen, "")
        set(:gbequivalence, "")
        set(:isostandard, nil)
        set(:isostandardtitle, "")
        set(:doctitle, "XXXX")
        set(:obsoletes, nil)
        set(:obsoletes_part, nil)
        set(:publisheddate, "XXX")
        set(:implementeddate, "XXX")
      end

      # Plain cover text for PDF, following the HTML cover's field rules.
      def cover_fields(xml)
        {
          **cover_agency_fields(xml),
          **cover_draft_fields(xml),
          **cover_date_fields(xml),
          "gb-security-line" => cover_security_field(xml),
          "gb-iso-relation" => cover_relation_field(xml),
          "gb-supersedes-label" => @labels["supercedes_lbl"],
        }
      end

      def cover_agency_fields(xml)
        scope, prefix, mandate = cover_gbtype(xml)
        issuer = cover_issuer(xml)
        agencies = GbAgencies::Agencies.new(@lang, @labels, issuer)
        {
          "gb-standard-class" => agencies.standard_class(scope, prefix,
                                                         mandate),
          "gb-issuer" => issuer ||
            Array(agencies.standard_agency(scope, prefix, mandate)).join(" "),
        }
      end

      def cover_gbtype(xml)
        { "gbscope" => "national", "gbprefix" => "GB",
          "gbmandate" => "mandatory" }.map do |key, default|
          xml.at(ns("//bibdata/ext/gbtype/#{key}"))&.text || default
        end
      end

      def cover_issuer_names(xml)
        contributor = xml.at(ns("//bibdata/contributor[role/@type='issuer']"))
        names = contributor&.xpath(ns("./organization/name")) || []
        names.reject { |n| n.text.strip.empty? }
      end

      def cover_issuer(xml)
        names = cover_issuer_names(xml)
        named = names.find { |n| n["language"] == @lang } || names.first
        named&.text&.strip
      end

      def cover_stage(xml)
        xml.xpath(ns("//bibdata/status/stage"))
          .map { |s| s.text.strip }.find { |s| /\A\d/.match?(s) }
      end

      def cover_draft_fields(xml)
        stage = cover_stage(xml)
        return {} unless stage && stage.to_i < 60

        key = draft_category(xml)
        key = @labels["stage_categories"]&.[](stage) if key.to_s.empty?
        {
          "gb-draft-category" => @labels["draft_categories"]&.[](key),
          "gb-completion-label" => @labels["completion_date"],
        }
      end

      def cover_date_fields(xml)
        {
          "gb-labelled-publisheddate" =>
            cover_labelled_date(xml, %w[published issued],
                                "publicationdate_lbl"),
          "gb-labelled-implementeddate" =>
            cover_labelled_date(xml, %w[implemented implementation],
                                "implementationdate_lbl"),
        }
      end

      def cover_labelled_date(xml, types, label)
        xml.xpath(ns("//bibdata/date")).each do |date|
          next unless types.include?(date["type"])

          value = date.at(ns("./on")) || date.at(ns("./from"))
          value and return "#{value.text} #{@labels[label]}"
        end
        nil
      end

      def cover_security_field(xml)
        classification = xml.at(ns("//bibdata/ext/security-classification"))
          &.text
        security_line(classification) unless classification.to_s.empty?
      end

      COVER_EQUIVALENCES = {
        "identical" => "IDT", "equivalent" => "MOD", "nonequivalent" => "NEQ"
      }.freeze

      def cover_adoption(xml)
        xml.xpath(ns("//bibdata/relation[@type='adoptedFrom']"))
          .find { |r| COVER_EQUIVALENCES.key?(r.at(ns("./description"))&.text) }
      end

      def cover_relation_field(xml)
        relation = cover_adoption(xml)
        code = relation&.at(ns("./bibitem/docidentifier[not(@scope) and " \
                               "not(@type='metanorma-ordinal')]"))&.text
        return if code.to_s.empty?

        equivalence = COVER_EQUIVALENCES[relation.at(ns("./description")).text]
        "#{code}#{@lang == 'zh' ? '，' : ', '}#{equivalence}"
      end

      def title(isoxml, _out)
        intro = isoxml.at(ns("//bibdata//title[@type='title-intro' and @language='zh']"))
        main = isoxml.at(ns("//bibdata//title[@type='title-main' and @language='zh']"))
        part = isoxml.at(ns("//bibdata//title[@type='title-part' and @language='zh']"))
        partnumber = part_number(isoxml)
        intro.nil? || set(:docmaintitlezh, intro.text + "&nbsp;")
        main.nil? || set(:docsubtitlezh, main.text)
        partnum = partnumber ? "#{part_label(partnumber, 'zh')}:" : ""
        part.nil? || set(:docparttitlezh,
                                  "&nbsp;#{partnum}#{part.text}")
      end

      def set_doctitle
        if @lang == "zh"
          set(:doctitle, get[:docmaintitlezh] + 
                       get[:docsubtitlezh] + get[:docparttitlezh])
        else
          set(:doctitle, get[:docmaintitleen] + 
                       get[:docsubtitleen] + get[:docparttitleen])
        end
      end

      def subtitle(isoxml, _out)
        intro = isoxml.at(ns("//bibdata//title[@type='title-intro' and @language='en']"))
        main = isoxml.at(ns("//bibdata//title[@type='title-main' and @language='en']"))
        part = isoxml.at(ns("//bibdata//title[@type='title-part' and @language='en']"))
        partnumber = part_number(isoxml)
        intro.nil? || set(:docmaintitleen, intro.text + "&mdash;")
        main.nil? || set(:docsubtitleen, main.text)
        partnum = partnumber ? "#{part_label(partnumber, 'en')}: " : ""
        part.nil? || set(:docparttitleen,
                                  "&mdash;#{partnum} #{part.text}")
        set_doctitle
      end

      def author(isoxml, _out)
        gbcommittee = isoxml.at(ns("//bibdata/ext/gbcommittee"))
        set(:committee, gbcommittee&.text)
      end

      STAGE_ABBRS_CN = {
        "00": "新工作项目建议",
        "10": "新工作项目",
        "20": "标准草案工作组讨论稿",
        "30": "标准草案征求意见稿",
        "40": "标准草案送审稿",
        "50": "标准草案报批稿",
        "60": "国家标准",
        "90": "(Review)",
        "95": "(Withdrawal)",
      }.freeze

      STATUS_CSS = {
        "00": "working-draft",
        "10": "working-draft",
        "20": "working-draft",
        "30": "committee-draft",
        "40": "draft-standard",
        "50": "draft-standard",
        "60": "standard",
        "90": "standard",
        "95": "obsolete",
      }

      def status_abbrev_cn(stage, _substage, iter, draft, doctype)
        return status_abbrev(stage, _substage, iter, draft, doctype) if @lang != "zh"
        stage_num = stage == "PRF" ? "60" : 
          (Metanorma::Gb::Converter::STAGE_ABBRS&.invert[stage]&.to_s || "??")
        stage = STAGE_ABBRS_CN[stage_num.to_sym] || "??"
        stage = "#{Rhoella.spellout(iter.to_i, locale: "zh", ruleset: "spellout-numbering").force_encoding("UTF-8")}次#{stage}" if iter
        stage = "Pre" + HTMLEntities.new.encode(stage, :hexadecimal) if draft =~ /^0\./
        stage
      end

      def docstatus(isoxml, _out)
        docstatus = isoxml.at(ns("//bibdata/status/stage"))
        set(:unpublished, true)
        if docstatus
          set(:stage, docstatus.text.to_i)
          set(:unpublished, unpublished(docstatus.text))
          set(:statusabbr, status_abbrev_cn(docstatus["abbreviation"],
                                            isoxml&.at(ns("//bibdata/status/substage"))&.text,
                                            isoxml&.at(ns("//bibdata/status/iteration"))&.text,
                                            isoxml&.at(ns("//version/draft"))&.text,
                                            isoxml&.at(ns("//bibdata/ext/doctype"))&.text))
          set(:status, STATUS_CSS[docstatus.text.to_sym])
          unpublished(docstatus.text) and
            set(:stageabbr, stage_name(docstatus))
          set(:stagelabel, stage_name(docstatus))
        end
      end

      # The 文稿类别 the document names (the draft-category attribute),
      # for a draft whose category the stage alone does not settle
      def draft_category(isoxml)
        isoxml.at(ns("//bibdata/ext/draftcategory"))&.text
      end

      def doctype(isoxml, out)
        super
        if drafting_explanation?(isoxml)
          set(:drafting_explanation, true)
          set(:doctype_display,
              @labels.dig("doctype_dict", "drafting-explanation"))
          set(:doctitle, drafting_explanation_title(isoxml))
        end
        @lang == "zh" and set(:doctypelabel, get[:doctype_display])
      end

      def drafting_explanation?(xml)
        xml.at(ns("//bibdata/ext/doctype#{NOLANG}"))&.text ==
          "drafting-explanation"
      end

      def drafting_explanation_title(xml)
        title(xml, nil)
        subtitle(xml, nil)
        @i18n.populate("drafting_explanation_title",
                       { "var1" => get[:doctitle] })
      end

      # The stage in the document language: the 文稿类别 of a draft —
      # the one the document names, else the one its stage implies — as
      # the cover states it in parentheses and the stage band names it;
      # 标准/Standard once published; the stage abbreviation otherwise.
      def stage_name(docstatus)
        labels = @i18n.get
        key = draft_category(docstatus.document) ||
          labels["stage_categories"]&.[](docstatus.text)
        labels["draft_categories"]&.[](key) ||
          (@lang == "zh" && STAGE_ABBRS_CN[docstatus.text.to_sym]) ||
          docstatus["abbreviation"]
      end

      def unpublished(status)
        status.to_i < 60
      end

      def docid1(isoxml, _out)
        dn = isoxml.at(ns("//bibdata/docidentifier[@type = 'gb']"))
        set(:docnumber, dn&.text)
      end

      def docid(isoxml, _out)
        docid1(isoxml, _out)
        gb_identifier(isoxml)
        gb_library_identifier(isoxml)
        gb_equivalence(isoxml)
      end

      ISO_STD_XPATH = "//bibdata/relation[xmlns:description[text() = 'equivalent' or "\
        "text() = 'identical' or text() = 'nonequivalent']]/bibitem".freeze

      def gb_equivalence(isoxml)
        isostdid = isoxml.at(ns("#{ISO_STD_XPATH}/docidentifier")) || return
        set(:isostandard, isostdid.text)
        isostdtitle = isoxml.at(ns("#{ISO_STD_XPATH}/title"))
        set(:isostandardtitle, isostdtitle.text) if isostdtitle
        eq = isoxml.at(ns("//bibdata/relation/description"))
        case eq.text
        when "equivalent" then set(:gbequivalence, "MOD")
        when "nonequivalent" then set(:gbequivalence, "NEQ")
        when "identical" then set(:gbequivalence, "IDT")
        end
      end

      def standard_class(scope, prefix, mandate)
        standardclassimg = get[:standardclassimg]
        ret = @agencies.standard_class(scope, prefix, mandate)
        return "<img class='logo' src='#{standardclassimg}' alt='#{ret}'></img>" if standardclassimg
        ret
      end

      def gb_identifier(isoxml)
        scope = isoxml.at(ns("//bibdata/ext/gbtype/gbscope"))&.text || "national"
        mandate = isoxml.at(ns("//bibdata/ext/gbtype/gbmandate"))&.text || "mandatory"
        prefix = isoxml.at(ns("//bibdata/ext/gbtype/gbprefix"))&.text || "XXX"
        docyear = isoxml&.at(ns("//bibdata/copyright/from"))&.text
        issuer = isoxml&.at(ns("//bibdata/contributor[role/@type = 'issuer']/"\
                               "organization/name"))&.text || "GB"
        @agencies = GbAgencies::Agencies.new(@lang, @labels, issuer)
        set(:docidentifier, get[:docnumber])
        set(:issuer, issuer)
        set(:standard_class, standard_class(scope, prefix, mandate))
        set(:standard_agency, @agencies.standard_agency(scope, prefix, mandate))
        if scope == "local"
          set(:gbprefix, "DB")
          set(:gblocalcode, prefix)
        else
          set(:gbprefix, prefix)
        end 
        set(:gbscope, scope)
      end

      def standard_logo(gbprefix)
        return nil unless gbprefix
        case gbprefix.downcase
        when "db" then "gb-standard-db"
        when "gb" then "gb-standard-gb"
        when "gjb" then "gb-standard-gjb"
        when "gm" then "gb-standard-gm"
        when "jjf" then "gb-standard-jjf"
        when "zb" then "gb-standard-zb"
        end
      end

      def gb_library_identifier(isoxml)
        ics = []
        ccs = []
        isoxml.xpath(ns("//bibdata/ext/ics/code")).each { |i| ics << i.text }
        isoxml.xpath(ns("//bibdata/ext/ccs")).each { |i| ccs << i.text }
        p = isoxml.at(ns("//bibdata/ext/plannumber"))
        set(:libraryid_ics, ics.empty? ? "XXX" : ics.join(", "))
        set(:libraryid_ccs, ccs.empty? ? "XXX" : ccs.join(", "))
        set(:libraryid_plan, p ? p.text : "XXX")
        sc = isoxml.at(ns("//bibdata/ext/security-classification"))&.text
        sc and set(:security_line, security_line(sc))
      end

      def security_line(classification)
        colon = @lang == "zh" ? "：" : ": "
        "#{@labels['security_lbl']}#{colon}#{classification}"
      end

      # The text: an attribute node interpolates as part="1".
      def part_number(isoxml)
        isoxml.at(ns("//bibdata/ext/structuredidentifier/project-number/" \
                     "@part"))&.text
      end

      def part_label(partnumber, lang)
        case lang
        when "en" then "Part #{partnumber}"
        when "zh" then "第#{partnumber}部分"
        end
      end

      def bibdate(isoxml, _out)
        super
        m = get
        if @lang == "zh"
          set(:labelled_publisheddate, m[:publisheddate] + " " +
              (@labels["publicationdate_lbl"] || ""))
          set(:labelled_implementeddate, m[:implementeddate] + " " +
              (@labels["implementationdate_lbl"] || ""))
        else
          set(:labelled_publisheddate, (@labels["publicationdate_lbl"] || "") +
              ": " + m[:publisheddate])
          set(:labelled_implementeddate,
              (@labels["implementationdate_lbl"] || "") + ": " +
              m[:implementeddate])
        end
      end
    end
  end
end
