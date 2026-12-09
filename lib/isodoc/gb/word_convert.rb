require_relative "base_convert"
require_relative "init"
require "isodoc"

module IsoDoc
  module Gb
    # A {Converter} implementation that generates GB output, and a document
    # schema encapsulation of the document for validation
    class WordConvert < IsoDoc::WordConvert
      def initialize(options)
        @common = IsoDoc::Gb::Common.new(options)
        @standardclassimg = options[:standardclassimg]
        @libdir = File.dirname(__FILE__)
        super
        @lang = "zh"
        @script = "Hans"
      end

      def default_fonts(options)
        script = options[:script] || "Hans"
        scope = options[:scope] || "national"
        {
          bodyfont: (script == "Hans" ? '"SimSun",serif' : '"Cambria",serif'),
          headerfont: (script == "Hans" ? '"SimHei",sans-serif' : '"Calibri",sans-serif'),
          monospacefont: '"Courier New",monospace',
          titlefont: (scope == "national" ? (script != "Hans" ? '"Cambria",serif' : '"SimSun",serif' ) :
                      (script == "Hans" ? '"SimHei",sans-serif' : '"Calibri",sans-serif' ))
        }
      end

      def fonts_options
        default_font_options = default_fonts(options)
        {
          bodyfont: options[:bodyfont] || default_font_options[:bodyfont],
          headerfont: options[:headerfont] || default_font_options[:headerfont],
          monospacefont: options[:monospacefont] || default_font_options[:monospacefont],
          titlefont: options[:titlefont] || default_font_options[:titlefont]
        }
      end

      def default_file_locations(options)
        {
          wordstylesheet: html_doc_path("wordstyle.scss"),
          standardstylesheet: html_doc_path("gb.scss"),
          header: html_doc_path("header.html"),
          wordcoverpage: html_doc_path("word_gb_titlepage_xhtml.html"),
          wordintropage: html_doc_path("word_gb_intro.html"),
          ulstyle: "l7",
          olstyle: "l10",
        }
      end

      ENDLINE = <<~END.freeze
      <v:line
 alt="" style='position:absolute;left:0;text-align:left;z-index:251662848;
 mso-wrap-edited:f;mso-width-percent:0;mso-height-percent:0;
 mso-width-percent:0;mso-height-percent:0'
 from="6.375cm,20.95pt" to="10.625cm,20.95pt"
 strokeweight="1.5pt"/>
      END

      def end_line(_isoxml, out)
        out.parent.add_child(ENDLINE)
      end

      def word_cleanup(docxml)
        @cleanup.title_cleanup(docxml.at('//div[@class="WordSection2"]'))
        merge_untitled_clause_paragraphs(docxml)
        super
      end

      UNTITLED_CLAUSE_STYLES = %w[
        UntitledClause UntitledClause1 UntitledClause2 UntitledClause3
        UntitledClause4 UntitledClause5
      ].freeze

      def clause_name(node, title, div, _header_class)
        style = untitled_clause_style(node, title) or return super
        untitled_clause_number(node, title, div, style)
      end

      def clause_parse_title(node, div, title, _out, _header_class = {})
        style = untitled_clause_style(node, title) or return super
        untitled_clause_number(node, title, div, style)
      end

      def untitled_clause_style(node, title)
        return unless title && title.parent == node
        return unless node.at_xpath(ns(<<~XPATH))
          self::clause[not(ancestor::annex)]
            [not(./title) and not(@inline-header = 'false')]
            [@inline-header = 'true' or @untitled = 'true']
            [./fmt-title//semx[@element = 'autonum']]
        XPATH

        depth = clause_title_depth(node, title).to_i
        UNTITLED_CLAUSE_STYLES[depth - 1] if (1..6).cover?(depth)
      end

      def untitled_clause_number(node, title, div, style)
        # Keep the number resolved in Presentation XML, including custom labels.
        # The paragraph style links to the Word list for subsequent editing.
        div.p(class: style, style: "mso-list:none") do |p|
          inline_header_title(p, node, title)
        end
      end

      def para_attrs(node)
        attrs = super
        if node.name == "p" && node.parent.name == "clause"
          attrs[:"data-clause-paragraph"] = "true"
        end
        attrs
      end

      def merge_untitled_clause_paragraphs(docxml)
        # Work backwards so that a merged paragraph cannot act as a number.
        docxml.css("p[data-clause-paragraph]").reverse_each do |body|
          body.delete("data-clause-paragraph")
          number = body.previous_element
          next unless number&.name == "p" &&
            UNTITLED_CLAUSE_STYLES.include?(number["class"])

          merge_untitled_clause_number(body, number)
        end
      end

      def merge_untitled_clause_number(body, number)
        body["class"] = [number["class"], body["class"]].compact.join(" ")
        body_style = body["style"]&.sub(/;\s*\z/, "")
        body["style"] = [body_style, number["style"]].compact.join(";")
        body.prepend_child(number.remove.children)
      end

      def example_table_parse(node, out)
        out.table **attr_code(id: node["id"], class: "example") do |t|
          t.tr do |tr|
            tr.td **EXAMPLE_TBL_ATTR do |td|
              node.at(ns("./name")).children.each { |n| parse(n, td) }
            end
            tr.td **{ valign: "top", class: "example" } do |td|
              node.children.each { |n| parse(n, td) unless n.name == "name" }
            end
          end
        end
      end

      def populate_template(docxml, format)
        meta = @meta.get.merge(@i18n.get).merge(@meta.fonts_options || {})
        logo = @common.format_logo(meta[:gbprefix], meta[:gbscope], format, @localdir)
        logofile = @meta.standard_logo(meta[:gbprefix])
        meta[:standard_agency_formatted] =
          @common.format_agency(meta[:standard_agency], format, @localdir)
        meta[:standard_logo] = logo
        template = liquid(docxml)
      template.render(meta.map { |k, v| [k.to_s, empty2nil(v)] }.to_h).
        gsub('&lt;', '&#x3c;').gsub('&gt;', '&#x3e;').gsub('&amp;', '&#x26;')
      end

      def make_body(xml, docxml)
        body_attr = { lang: "EN-US", link: "blue", vlink: "#954F72" }
        xml.body **body_attr do |body|
          make_body1(body, docxml)
          make_body2(body, docxml)
          make_body3(body, docxml)
          colophon(body, docxml)
        end
      end

      def colophon(body, docxml)
        body.br **{ clear: "all", style: "page-break-before:left;"\
                    "mso-break-type:section-break" }
        body.div **{ class: "colophon" } do |div|
          div.p **{ class: "colophon" }  do |p|
            p << l10n(@meta.get[:standard_class]) # TODO break up into lines if needed
          end
          div.p **{ class: "colophon" }  do |p|
            p << l10n("#{@meta.get[:docsubtitlezh]}")
          end
          div.p **{ class: "colophon" }  do |p|
            p << l10n("#{@meta.get[:docidentifier]}")
          end
        end
      end

      include BaseConvert
      include Init
    end
  end
end
