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
        current = document.xpath("//w:sectPr[not(ancestor::w:sectPrChange)]",
                                 NAMESPACES)
        @sections = current.map do |sect|
          build_section(zip, sect, rels)
        end
      end
    end

    private

    def build_section(zip, sect, rels)
      Section.new(margins(sect), title_page?(sect), page_number_type(sect),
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

    # Complete field instructions in order of field start. A complex field's
    # instruction can be split across several instrText runs, so the text is
    # gathered between its begin and separate/end fldChar markers.
    def fields(xml)
      instructions = []
      open_fields = []
      xml.xpath("//w:fldSimple | //w:fldChar | //w:instrText",
                NAMESPACES).each do |node|
        collect_field(node, instructions, open_fields)
      end
      instructions.map { |i| i.strip.gsub(/\s+/, " ") }
    end

    def collect_field(node, instructions, open_fields)
      case node.name
      when "fldSimple"
        instructions << node.attribute_with_ns("instr", WORD_NAMESPACE).to_s
      when "fldChar" then track_field_char(node, instructions, open_fields)
      else open_fields.last&.then { |f| f[:text] << node.text if f[:open] }
      end
    end

    def track_field_char(node, instructions, open_fields)
      case node.attribute_with_ns("fldCharType", WORD_NAMESPACE)&.value
      when "begin"
        instructions << ""
        open_fields << { index: instructions.size - 1, text: +"", open: true }
      when "separate"
        close_instruction(instructions, open_fields.last)
      when "end"
        close_instruction(instructions, open_fields.pop)
      end
    end

    def close_instruction(instructions, field)
      return unless field&.fetch(:open)

      instructions[field[:index]] = field[:text]
      field[:open] = false
    end

    # w:titlePg is an on/off element: present means on unless w:val is false
    def title_page?(sect)
      node = sect.at_xpath("w:titlePg", NAMESPACES)
      return false unless node

      !%w[0 false off].include?(node.attribute_with_ns("val",
                                                       WORD_NAMESPACE)&.value)
    end

    def relationship_targets(zip)
      rels = read_xml(zip, "word/_rels/document.xml.rels")
      rels.root.elements.to_h do |rel|
        target = rel["Target"]
        part = if target.start_with?("/")
                 target.delete_prefix("/")
               else
                 File.join("word", target)
               end
        [rel["Id"], part]
      end
    end

    def read_xml(zip, part)
      Nokogiri::XML(zip.read(part)) { |config| config.strict.nonet }
    end
  end
end
