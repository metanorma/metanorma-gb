require "gb_agencies"

module Metanorma
  module Gb
    class Validate < Iso::Validate
      # The old RNG pass is retired with the model-based pipeline (the
      # iso-main pattern): gbstandard.rng predates the current semantic
      # model, and gb ships no generated compile schema.
      def validate(doc)
        @log.add_error_ranges(doc)
        content_validate(doc)
      end

      def content_validate(doc)
        @agencyclass ||=
          GbAgencies::Agencies.new(doc.at("//language")&.text, {}, "")
        super
        bilingual_terms_validate(doc.root)
        issuer_validate(doc.root)
        prefix_validate(doc.root)
        bibdata_validate(doc.root)
        title_intro_validate(doc.root)
        title_main_validate(doc.root)
        title_part_validate(doc.root)
        @agencyclass.gbtype_validate(doc.root.at("//gbscope")&.text, doc.root.at("//gbprefix")&.text)
      end

      # Layer 3's NormativeBibitemRule has no GB profile (model_validate
      # below is a no-op), so keep the DIR 2 check on the GB code list.
      def normref_validate(root)
        super
        root.xpath("//references[@normative = 'true']/bibitem").each do |b|
          id = b.at("./docidentifier")&.text.to_s
          next if /^(ISO|IEC)\b/.match?(id) || gbcode_regexp.match?(id)

          @log.add(:ISO_42, b, params: [id])
        end
      end

      # The GB code alternation is long; compile it once per validator
      # instead of once per normative bibitem.
      def gbcode_regexp
        @gbcode_regexp ||= /^#{Converter::GBCODE}(?![A-Za-z])/
      end

      # ISO Layer-3 model rules target the ISO root and have no GB
      # profile; the RNG pass went with them.
      def model_validate(_doc); end

      # GB/T 1.1-2020 sets the presentation rules for GB standards; the
      # ISO House Style text lints inherited from Iso::Validate are ISO
      # conventions and misfire on GB text: "50%" has no space before the
      # percent sign in Chinese typography, hex byte strings such as
      # "3F"/"78cd" read as number + SI unit (F, cd), and dotted initials
      # in author names ("C.J") trip the abbreviation lint. The structural
      # guides (examples/notes may not contain requirements) and the GB
      # rules (issuer, prefix, bilingual terms, ...) are unaffected.
      def style(_node, _text); end

      def bibdata_validate(doc)
        doctype_validate(doc)
        script_validate(doc)
      end

      def doctype_validate(xmldoc)
        doctype = xmldoc&.at("//bibdata/ext/doctype")&.text
        %w(standard recommendation drafting-explanation).include? doctype or
          @log.add(:GB_5, nil, params: [doctype])
      end

      def script_validate(xmldoc)
        script = xmldoc&.at("//bibdata/script")&.text
        %(Hans Latn).include?(script) or
          @log.add(:GB_6, nil, params: [script])
      end

      def prefix_validate(root)
        prefix = root&.at("//gbprefix")&.text
        scope = root&.at("//gbscope")&.text
        scope_validate(scope)
        case scope
        when "group"
          /^[A-Za-z]{3,6}$/.match(prefix) or
            @log.add(:GB_7, nil, params: [prefix])
        when "enterprise"
          /^[A-Z0-9]{3,}$/.match(prefix) or
            @log.add(:GB_8, nil, params: [prefix])
        when "sector"
          %w(AQ BB CB CH CJ CY DA DB DL DZ EJ FZ GA GH GM GY HB HG HJ HS HY
             JB JC JG JR JT JY LB LD LS LY MH MT MZ NY QB QC QJ QX SB SC SH
             SJ SL SN SY TB TD TJ TY WB WH WJ WM WS WW XB YB YC YD YS YY YZ
             ZY).include? prefix or
             @log.add(:GB_9, nil, params: [prefix])
        when "local"
          %w(11 12 13 14 15 21 22 23 31 32 33 34 35 36 37 41 42 43 44 45 46
             50 51 52 53 54 61 62 63 64 65 71 81 82 end).include? prefix or
             @log.add(:GB_10, nil, params: [prefix])
        when "national"
          %w(GB GBZ GJB GBn GHZB GWPB JJF JJG).include? prefix or
            @log.add(:GB_11, nil, params: [prefix])
        end
      end

      def scope_validate(scope)
        Scopes::ALL.include?(scope) or @log.add(:GB_21, nil, params: [scope])
      end

      def issuer_validate(root)
        issuer = root&.at("//bibdata/contributor[role/@type = 'issuer']/"\
                          "organization/name")&.text
        scope = root&.at("//gbscope")&.text
        if %w(enterprise group).include?(scope) && issuer == "GB"
          @log.add(:GB_12, nil, params: [scope])
        end
      end

      def check_bilingual(t, element)
        zh = bilingual_designation_text(t, element, "zh")
        en = bilingual_designation_text(t, element, "en")
        en.empty? && !zh.empty? && @log.add(:GB_13, t, params: [element, zh])
        !en.empty? && zh.empty? && @log.add(:GB_14, t, params: [element, en])
      end

      # The designation's language can sit on the element or on the
      # string it carries; the model emits both shapes.
      #
      # Not `designation_text`: metanorma-standoc's Validate gained its own
      # single-argument `designation_text(name)` (the STANDOC_24
      # duplicate-designation check), and this class inherits
      # `preferred_validate` from it. Shadowing that method with a
      # three-argument helper made the inherited check raise
      # ArgumentError (mn-samples-gb#55).
      #
      # One string query serves both questions — whether this designation
      # carries the wanted language, and whether it carries any language at
      # all — where the previous shape asked them separately.
      def bilingual_designation_text(t, element, lang)
        t.xpath(".//#{element}").each do |d|
          strings = d.xpath(".//string[@language]")
          matched = strings.select { |s| s["language"] == lang }
          return matched.map(&:text).join unless matched.empty?

          next unless strings.empty?
          d["language"] == lang && !d.text.strip.empty? and return d.text
        end
        ""
      end

      def bilingual_terms_validate(root)
        root.xpath("//term").each do |t|
          check_bilingual(t, "preferred")
          check_bilingual(t, "admitted")
          check_bilingual(t, "deprecates")
        end
      end

      def title_intro_validate(root)
        title_intro_en = root.at("//title[@type='title-intro' and @language='en']")
        title_intro_zh = root.at("//title[@type='title-intro' and @language='zh']")
        if title_intro_en.nil? && !title_intro_zh.nil?
          @log.add(:GB_15, title_intro_zh)
        end
        if !title_intro_en.nil? && title_intro_zh.nil?
          @log.add(:GB_16, title_intro_en)
        end
      end

      def title_main_validate(root)
        title_main_en = root.at("//title[@type='title-main' and @language='en']")
        title_main_zh = root.at("//title[@type='title-main' and @language='zh']")
        if title_main_en.nil? && !title_main_zh.nil?
          @log.add(:GB_17, title_main_zh)
        end
        if !title_main_en.nil? && title_main_zh.nil?
          @log.add(:GB_18, title_main_en)
        end
      end

      def title_part_validate(root)
        title_part_en = root.at("//title[@type='title-part' and @language='en']")
        title_part_zh = root.at("//title[@type='title-part' and @language='zh']")
        if title_part_en.nil? && !title_part_zh.nil?
          @log.add(:GB_19, title_part_en)
        end
        if !title_part_en.nil? && title_part_zh.nil?
          @log.add(:GB_20, title_part_zh)
        end
      end
    end
  end
end
