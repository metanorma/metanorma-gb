require "gb_agencies"

module Metanorma
  module Gb
    class Cleanup < Iso::Cleanup
      def copied_instance_variables
        super + %i[draft keepboilerplate]
      end

      def termdef_cleanup(xmldoc)
        super
        # TODO this should become variant tag
        localisedstr(xmldoc)
      end

      ROMAN_TEXT = /\s*[a-z\u00c0-\u00d6\u00d8-\u00f0\u0100-\u0240]/i
      HAN_TEXT = /\s*[\u4e00-\u9fff]+/

      LOCALISED_ELEMS = "//admitted | //deprecates | //preferred | //prefix | "\
        "//initial | //addition | //surname | //forename | //name | "\
        "//abbreviation | //role/description | //affiliation/description | "\
        "//bibdata/item | //bibitem/title | //bibdata/formattedref | "\
        "//bibitem/formattedref | //bibdata/note | //bibitem/note | "\
        "//bibdata/abstract | //bibitem/note ".freeze

      MUST_LOCALISE_ELEMS = %w{admitted deprecates preferred}.freeze

      def localisedstr(xmldoc)
        xmldoc.xpath(LOCALISED_ELEMS).each do |zh|
          if zh.at("./string")
            extract_localisedstrings(zh)
          elsif MUST_LOCALISE_ELEMS.include? zh.name
            duplicate_localisedstrings(zh)
          end
        end
      end

      # element consists solely of localised strings, with no attributes
      def extract_localisedstrings(elem)
        elem.xpath("./string").each do |s|
          s.name = elem.name
        end
        elem.replace(elem.children)
      end

      def text_clean(text)
        text.gsub(/^\s*/, "").gsub(/</, "&lt;").gsub(/>/, "&gt;")
      end

      def duplicate_localisedstrings(zh)
        en = zh.dup.remove
        zh.after(en).after(" ")
        zh["language"] = "zh"
        en["language"] = "en"
        if zh.at(".//string[@language]")
          localise_language_strings(zh, "zh")
          localise_language_strings(en, "en")
        else
          en.traverse do |c|
            c.text? && c.content = text_clean(c.text.gsub(HAN_TEXT, ""))
          end
          zh.traverse do |c|
            c.text? && c.content = text_clean(c.text.gsub(ROMAN_TEXT, ""))
          end
        end
      end

      # Language-tagged inline markup ([en]#...# / [zh]#...#) arrives as
      # <string language="..."> elements: each copy keeps its own language's
      # strings and drops the rest. The script-stripping regexes of the
      # plain-text case cannot be used here — they eat the Latin letters out
      # of terms like "SM2 algorithm" (leaving "2").
      def localise_language_strings(elem, lang)
        elem.xpath(".//string[@language]").each do |s|
          if s["language"] == lang
            s.replace(s.children)
          else
            s.remove
          end
        end
        elem.traverse do |c|
          c.text? && c.content = text_clean(c.text)
        end
      end

      def termdef_boilerplate_cleanup(xmldoc)
        return if @keepboilerplate
        super
      end

      def cleanup(xmldoc)
        lang = xmldoc.at("//language")&.text
        @agencyclass = GbAgencies::Agencies.new(lang, {}, "")
        super
        contributor_cleanup(xmldoc)
        xmldoc
      end

      def docidentifier_cleanup(xmldoc)
        id = xmldoc.at("//bibdata/docidentifier[@type = 'gb']") or return
        scope = xmldoc.at("//gbscope")&.text
        prefix = xmldoc.at("//gbprefix")&.text
        mand = xmldoc.at("//gbmandate")&.text || "mandatory"
        idtext = @agencyclass.docidentifier(scope, prefix, mand, nil, id.text)
        id.content = idtext&.gsub(/\&#x2002;/, " ")
        id = xmldoc.at("//bibdata/ext/structuredidentifier/"\
                       "project-number") or return
        idtext = @agencyclass.docidentifier(scope, prefix, mand, nil, id.text)
        id.content = idtext&.gsub(/\&#x2002;/, " ")
      end

      def committee_cleanup(xmldoc)
        lang = xmldoc.at("//language")&.text || "zh"
        xmldoc.xpath("//gbcommittee").group_by { |c| c["type"] }
          .each do |_, committees|
            names = committee_names(committees, lang)
            xmldoc.at("//bibdata/contributor").next =
              "<contributor><role type='technical-committee'/><organization>"\
              "#{names}</organization></contributor>"
          end
      end

      # The language-tagged committee names: the language attribute when the
      # gbcommittee carries one, the document language for the plain name
      # when language variants sit beside it.
      def committee_names(committees, lang)
        tagged = committees.any? { |c| c["language"] }
        committees.map do |c|
          l = c["language"] || (tagged ? lang : nil)
          l ? %(<name language="#{l}">#{c.text}</name>) : "<name>#{c.text}</name>"
        end.join
      end

      def agency_value(issuer, scope, prefix, mandate)
        agency = issuer.content
        agency == "GB" and
          agency = @agencyclass.standard_agency1(scope, prefix, mandate)
        agency = "GB" if agency.nil? || agency.empty?
        agency
      end

      def contributor_cleanup(xmldoc)
        issuer = xmldoc.at("//bibdata/contributor[role/@type = 'issuer']/"\
                           "organization/name")
        scope = xmldoc.at("//gbscope")&.text
        prefix = xmldoc.at("//gbprefix")&.text
        mandate = xmldoc.at("//gbmandate")&.text || "mandatory"
        agency = agency_value(issuer, scope, prefix, mandate)
        owner = xmldoc.at("//copyright/owner/organization/name")
        owner.content = agency
        issuer.content = agency
        committee_cleanup(xmldoc)
      end

      def omit_docid_prefix(prefix)
        prefix.nil? || prefix.empty? and return true
        %w(ISO IEC IEV ITU W3C BIPM NIST BSI CEN EASC csd metanorma
           repository metanorma-ordinal author-date title
           Chinese\ Standard).include? prefix
      end

      # gb ships boilerplate.xml (standoc's XML boilerplate), not iso's
      # boilerplate.adoc
      def boilerplate_file(_xmldoc)
        File.join(@libdir, "boilerplate.xml")
      end

      def boilerplate_cleanup(xmldoc)
        isodoc = boilerplate_isodoc(xmldoc)
        initial_boilerplate(xmldoc, isodoc)
        return if @keepboilerplate

        return if xmldoc.at("//bibdata/ext/doctype")&.text ==
          "drafting-explanation"

        foreword_drafting_cleanup(xmldoc) if isodoc
        xmldoc.xpath(self.class::TERM_CLAUSE).each do |f|
          term_defs_boilerplate(f.at("./title"),
                                xmldoc.xpath(".//termdocsource"),
                                f.at(".//term"), f.at(".//p"), isodoc)
        end
        f = xmldoc.at(self.class::NORM_REF) and
          norm_ref_preface(f, isodoc)
      end

      def foreword_drafting_cleanup(xmldoc)
        sentences = foreword_drafting_sentences(xmldoc.root.at("bibdata"))
        return if sentences.empty?

        foreword = xmldoc.root.at("preface/foreword") || create_foreword(xmldoc)
        append_credits(xmldoc, foreword, sentences)
      end

      def append_credits(xmldoc, foreword, sentences)
        existing = foreword.xpath("./p").map { |p| drafting_text(p.text) }
        (sentences - existing).each do |sentence|
          foreword.add_child(drafting_node(xmldoc, "p", sentence))
        end
      end

      # Nodes are made by the document itself: fragments parsed from a string
      # belong to another document and are dropped when the XML is rebuilt
      # (:sectioned-semantic:).
      def drafting_node(xmldoc, name, text = nil)
        node = xmldoc.create_element(name)
        node.content = text if text
        node
      end

      def drafting_text(text)
        text.gsub(/[[:space:]]+/, " ").strip
      end

      def foreword_drafting_sentences(bibdata)
        separator = @lang == "en" ? ", " : "、"
        foreword_drafting_names(bibdata).filter_map do |key, names|
          next if names.empty?

          @i18n.public_send(key).sub("{{ var1 }}") { names.join(separator) }
        end
      end

      DRAFTING_ORGANIZATION_ROLES = {
        proposer: :foreword_proposer,
        authority: :foreword_authority,
        author: :foreword_drafting_orgs,
      }.freeze

      def foreword_drafting_names(bibdata)
        DRAFTING_ORGANIZATION_ROLES.to_h do |role, key|
          organizations = bibdata.xpath(
            "contributor[role/@type = '#{role}']/organization",
          )
          names = organizations.filter_map do |org|
            drafting_name(org.xpath("name"))
          end
          [key, names.uniq]
        end.merge(foreword_drafters: foreword_drafters(bibdata))
      end

      def foreword_drafters(bibdata)
        bibdata.xpath("contributor[role/@type = 'author']/person/name")
          .filter_map do |name|
            drafting_name(name.xpath("completename")) ||
              drafting_name(name.xpath("surname"))
          end
      end

      def drafting_name(nodes)
        names = nodes.reject { |node| drafting_text(node.text).empty? }
        preferred = names.find { |node| node["language"] == @lang }
        (preferred || names.first)&.then { |node| drafting_text(node.text) }
      end

      def drafting_preface(xmldoc)
        xmldoc.root.at("preface") || begin
          preface = drafting_node(xmldoc, "preface")
          xmldoc.root.at("sections").add_previous_sibling(preface)
          preface
        end
      end

      def create_foreword(xmldoc)
        preface = drafting_preface(xmldoc)
        following = preface.elements.find { |node| node.name != "abstract" }
        foreword = drafting_node(xmldoc, "foreword")
        if following
          following.add_previous_sibling(foreword)
        else
          preface.add_child(foreword)
        end
        foreword.add_child(drafting_node(xmldoc, "title", @i18n.foreword))
        foreword
      end
    end
  end
end
