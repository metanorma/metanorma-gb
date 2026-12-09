require "nokogiri"
require "zip"

module Set2025
  # Reads the section properties of a .docx/.dotx in document order, with the
  # header/footer parts they reference and the field instructions in each.
  class DocxSections
    WORD_NAMESPACE = "http://schemas.openxmlformats.org/wordprocessingml/2006/main".freeze
    REL_NAMESPACE = "http://schemas.openxmlformats.org/officeDocument/2006/relationships".freeze
    NAMESPACES = { "w" => WORD_NAMESPACE }.freeze

    Part = Struct.new(:type, :target, :xml, :fields)
    Section = Struct.new(:margins, :title_page, :page_number_type, :headers,
                         :footers) do
      def header_fields(type = "default")
        headers[type]&.fields || []
      end

      def footer_fields(type = "default")
        footers[type]&.fields || []
      end
    end

    attr_reader :sections

    def initialize(path)
      Zip::File.open(path) do |zip|
        document = read_xml(zip, "word/document.xml")
        rels = relationship_targets(zip)
        @sections = document.xpath("//w:sectPr", NAMESPACES).map do |sect|
          build_section(zip, sect, rels)
        end
      end
    end

    private

    def build_section(zip, sect, rels)
      Section.new(margins(sect), !sect.at_xpath("w:titlePg", NAMESPACES).nil?,
                  page_number_type(sect),
                  parts(zip, sect, rels, "header"),
                  parts(zip, sect, rels, "footer"))
    end

    def margins(sect)
      mar = sect.at_xpath("w:pgMar", NAMESPACES)
      return {} unless mar

      mar.attribute_nodes.to_h { |a| [a.name.to_sym, a.value.to_i] }
    end

    def page_number_type(sect)
      num = sect.at_xpath("w:pgNumType", NAMESPACES)
      num ? num.attribute_nodes.to_h { |a| [a.name.to_sym, a.value] } : nil
    end

    def parts(zip, sect, rels, kind)
      sect.xpath("w:#{kind}Reference", NAMESPACES).to_h do |ref|
        type = ref.attribute_with_ns("type", WORD_NAMESPACE).value
        id = ref.attribute_with_ns("id", REL_NAMESPACE).value
        target = rels.fetch(id)
        xml = read_xml(zip, target)
        [type, Part.new(type, target, xml, fields(xml))]
      end
    end

    # fldSimple instructions and complex-field instrText, in document order
    def fields(xml)
      xml.xpath("//w:fldSimple/@w:instr | //w:instrText", NAMESPACES)
        .map { |n| n.text.strip.gsub(/\s+/, " ") }
    end

    def relationship_targets(zip)
      rels = read_xml(zip, "word/_rels/document.xml.rels")
      rels.root.elements.to_h do |rel|
        [rel["Id"], File.join("word", rel["Target"])]
      end
    end

    def read_xml(zip, part)
      Nokogiri::XML(zip.read(part)) { |config| config.strict.nonet }
    end
  end
end
