require "nokogiri"
require "zip"

module Set2025
  class DocxPackage
    WORD_NAMESPACE = "http://schemas.openxmlformats.org/wordprocessingml/2006/main".freeze
    NAMESPACES = { "w" => WORD_NAMESPACE }.freeze

    # rubocop:disable Style/AccessorGrouping
    attr_reader :paragraph_styles, :run_styles, :style_names_by_id
    attr_reader :paragraph_sequence, :next_styles_by_id
    # rubocop:enable Style/AccessorGrouping

    def defined_styles
      style_names_by_id.keys
    end

    # Keep the original readers in the same ZIP read as the new readers.
    # rubocop:disable Metrics/AbcSize
    def initialize(path)
      Zip::File.open(path) do |zip|
        document = read_xml(zip, "word/document.xml")
        styles = read_xml(zip, "word/styles.xml")

        @paragraph_sequence = read_paragraph_sequence(document)
        @next_styles_by_id = read_next_styles(styles)

        @paragraph_styles = values(document, "//w:p/w:pPr/w:pStyle/@w:val")
        @run_styles = values(document, "//w:r/w:rPr/w:rStyle/@w:val")
        @style_names_by_id = styles.xpath("/w:styles/w:style[@w:styleId]",
                                          NAMESPACES).to_h do |style|
          id = style.at_xpath("@w:styleId", NAMESPACES).value
          name = style.at_xpath("w:name/@w:val", NAMESPACES)&.value
          [id, name]
        end
      end
    end

    # rubocop:enable Metrics/AbcSize

    private

    def read_paragraph_sequence(document)
      document.xpath("/w:document/w:body//w:p",
                     NAMESPACES).map do |paragraph|
        paragraph.at_xpath("w:pPr/w:pStyle/@w:val", NAMESPACES)&.value
      end
    end

    def read_next_styles(styles)
      styles.xpath("/w:styles/w:style[@w:styleId]",
                   NAMESPACES).to_h do |style|
        id = style.at_xpath("@w:styleId", NAMESPACES).value
        [id, style.at_xpath("w:next/@w:val", NAMESPACES)&.value]
      end
    end

    def read_xml(zip, part)
      Nokogiri::XML(zip.read(part)) { |config| config.strict.nonet }
    end

    def values(xml, xpath)
      xml.xpath(xpath, NAMESPACES).map(&:value)
    end
  end
end
