require "metanorma/processor"
require "metanorma/gb/html"
require "isodoc/gb/docx"
require "isodoc/gb/docx/templates"
require "tmpdir"

module Metanorma
  module Gb
    class Processor < Metanorma::Processor

      def initialize
        @short = :gb
        @input_format = :asciidoc
        @asciidoctor_backend = :gb
      end

      def output_formats
        super.merge(
          html: "html",
          doc: "doc",
          docx: "docx",
          pdf: "pdf",
        )
      end

      def use_presentation_xml(ext)
        %i[doc docx].include?(ext) || super
      end

      def version
        "Metanorma::Gb #{Metanorma::Gb::VERSION}"
      end

      def fonts_manifest
        {
          "SimHei" => nil,
          "SimSun" => nil,
          "Calibri" => nil,
          "Cambria" => nil,
          "Cambria Math" => nil,
          "Courier New" => nil,
        }
      end

      def extract_options(file)
        head = file.sub(/\n\n.*$/m, "\n")
        /\n:standard-logo-img: (?<standardlogoimg>[^\n]+)\n/ =~ head
        /\n:standard-class-img: (?<standardclassimg>[^\n]+)\n/ =~ head
        /\n:standard-issuer-img: (?<standardissuerimg>[^\n]+)\n/ =~ head
        /\n:title-font: (?<titlefont>[^\n]+)\n/ =~ head
        new_options = {
          standardlogoimg: defined?(standardlogoimg) ? standardlogoimg : nil,
          standardclassimg: defined?(standardclassimg) ? standardclassimg : nil,
          standardissuerimg: defined?(standardissuerimg) ? standardissuerimg : nil,
          titlefont: defined?(titlefont) ? titlefont : nil,
        }.reject { |_, val| val.nil? }
        super.merge(new_options)
      end

      def output(isodoc_node, inname, outname, format, options={})
        case format
        when :html
          fonts = { body: options[:bodyfont], header: options[:headerfont],
                    monospace: options[:monospacefont] }.compact
          lang, script = html_language_script(inname, options)
          Metanorma::Core::Isodoc.create(
            :gb, presxml: false, html_engine: :document,
                 lang: lang,
                 script: script,
                 i18nyaml: Metanorma::Gb::Html.i18n_yaml(lang),
                 fonts: fonts.empty? ? nil : fonts
          ).convert(inname, isodoc_node, nil, outname)
        when :doc, :docx
          output_docx(isodoc_node || File.read(inname), outname)
        when :pdf
          IsoDoc::Gb::PdfConvert.new(options).convert(inname, isodoc_node, nil, outname)
        when :presentation
          IsoDoc::Gb::PresentationXMLConvert.new(options).convert(inname, isodoc_node, nil, outname)
        else
          super
        end
      end

      # The compile path's processor options carry no document language or
      # script: read them from the presentation XML (the document's declared
      # :language: / :script:). They pick the i18n table the HTML engine
      # resolves its reader-chrome labels from.
      def html_language_script(inname, options)
        xml = File.file?(inname.to_s) ? File.read(inname) : ""
        lang = options[:language] ||
          xml[%r{<language[^>]*>([^<]+)</language>}i, 1] || "en"
        script = options[:script] ||
          xml[%r{<script[^>]*>([^<]+)</script>}i, 1] || "Latn"
        [lang, script]
      end

      private

      def output_docx(xml, outname)
        template = docx_template(xml)
        adapter = IsoDoc::Gb::Docx::Adapter.new(template_path: template)
        return adapter.convert(xml, outname) if File.extname(outname) == ".docx"

        # The adapter selects MHTML for .doc paths, so stage a DOCX package.
        Dir.mktmpdir("gb-docx", File.dirname(outname)) do |dir|
          path = File.join(dir, "output.docx")
          adapter.convert(xml, path)
          File.rename(path, outname)
          outname
        end
      end

      def docx_template(xml)
        doc = Nokogiri::XML(xml.to_s)
        doc.remove_namespaces!
        type = doc.at_xpath("/metanorma/bibdata/ext/gbtype")
        IsoDoc::Gb::Docx::Templates.template_path(
          type&.at_xpath("gbscope")&.text,
          type&.at_xpath("gbmandate")&.text,
        )
      end
    end
  end
end
