require "nokogiri"
require "zip"

module Set2025
  class DocxPackage
    WORD_NAMESPACE = "http://schemas.openxmlformats.org/wordprocessingml/2006/main".freeze
    NAMESPACES = { "w" => WORD_NAMESPACE }.freeze

    attr_reader :paragraph_styles, :run_styles, :defined_styles

    def initialize(path)
      Zip::File.open(path) do |zip|
        document = read_xml(zip, "word/document.xml")
        styles = read_xml(zip, "word/styles.xml")

        @paragraph_styles = values(document, "//w:p/w:pPr/w:pStyle/@w:val")
        @run_styles = values(document, "//w:r/w:rPr/w:rStyle/@w:val")
        @defined_styles = values(styles, "/w:styles/w:style/@w:styleId")
      end
    end

    private

    def read_xml(zip, part)
      Nokogiri::XML(zip.read(part)) { |config| config.strict.nonet }
    end

    def values(xml, xpath)
      xml.xpath(xpath, NAMESPACES).map(&:value)
    end
  end
end
