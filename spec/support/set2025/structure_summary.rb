require "yaml"
require_relative "docx_package"

module Set2025
  class StructureSummary < DocxPackage
    STYLE_MAPPING = File.expand_path("../../../data/gb/style_mapping.yml",
                                     __dir__).freeze
    COVER_FIELDS = YAML.safe_load_file(STYLE_MAPPING).fetch("constructs")
      .transform_values do |constructs|
        Array(constructs).grep(%r{\Acover/}) - ["cover/p"]
      end.freeze

    attr_reader :sections, :numbering, :cover_fields, :style_usage

    def initialize(path)
      super
      Zip::File.open(path) do |zip|
        read_document_structure(read_xml(zip, "word/document.xml"))
        @numbering = numbering_definitions(zip)
      end
    end

    # Called on the candidate; counts of style uses deliberately do not matter.
    def differences(golden)
      section_differences(golden) +
        numbering_differences(golden) +
        item_differences(cover_fields, golden.cover_fields, "cover field") +
        style_differences(golden)
    end

    private

    def read_document_structure(document)
      document.xpath("//w:sectPrChange", NAMESPACES).remove
      @sections = document.xpath("//w:sectPr", NAMESPACES).map do |section|
        structure(section)
      end
      @cover_fields = cover_field_names(document)
      table_styles = values(document, "//w:tblPr/w:tblStyle/@w:val")
      @style_usage = (paragraph_styles + run_styles + table_styles).tally
    end

    # Preserve properties and attributes, but not text, namespace prefixes,
    # attribute order or Word's editing-session identifiers.
    def structure(node)
      [node.namespace&.href, node.name, structural_attributes(node),
       node.element_children.map { |child| structure(child) }]
    end

    def structural_attributes(node)
      node.attribute_nodes.reject { |attribute| local_id?(node, attribute) }
        .map do |attribute|
        [attribute.namespace&.href.to_s, attribute.name, attribute.value]
      end.sort
    end

    def local_id?(node, attribute)
      return relationship_id?(node, attribute) unless
        attribute.namespace&.href == WORD_NAMESPACE

      attribute.name.start_with?("rsid") ||
        (node.name == "num" && attribute.name == "numId")
    end

    def relationship_id?(node, attribute)
      namespace = "http://schemas.openxmlformats.org/" \
                  "officeDocument/2006/relationships"
      %w[headerReference footerReference].include?(node.name) &&
        attribute.namespace&.href == namespace && attribute.name == "id"
    end

    def numbering_definitions(zip)
      return {} unless zip.find_entry("word/numbering.xml")

      xml = read_xml(zip, "word/numbering.xml")
      xml.xpath("/w:numbering/w:abstractNum | /w:numbering/w:num",
                NAMESPACES).to_h do |node|
        id = node.at_xpath("@w:#{node.name}Id", NAMESPACES).value
        ["#{node.name} #{id}", structure(node)]
      end
    end

    # DOCX has no universal cover marker. Use the first section/page boundary;
    # a single-section document without an explicit page break is all cover.
    def cover_field_names(document)
      nodes = document.xpath("/w:document/w:body//*", NAMESPACES)
      closing_paragraph = nil
      cover_nodes = nodes.take_while do |node|
        break_outside = closing_paragraph &&
          !node.ancestors.include?(closing_paragraph)
        next false if break_outside
        next true unless cover_boundary?(node)

        # Paragraph-level section properties end the section after its content.
        closing_paragraph = node.at_xpath(
          "self::w:sectPr/parent::w:pPr/parent::w:p", NAMESPACES
        )
      end
      fields_in_order(cover_nodes)
    end

    def fields_in_order(cover_nodes)
      styles = paragraph_sequence.each
      cover_nodes.flat_map do |node|
        if node.namespace&.href == WORD_NAMESPACE && node.name == "p"
          COVER_FIELDS.fetch(style_names_by_id[styles.next], [])
        else
          Array(field_name(node))
        end
      end
    end

    def field_name(node)
      return unless node.namespace&.href == WORD_NAMESPACE

      case node.name
      when "sdtPr"
        control_name(node)
      when "ffData"
        name = values(node, "w:name/@w:val").first
        name.to_s.empty? ? "unnamed form field" : name
      end
    end

    def cover_boundary?(node)
      return false unless node.namespace&.href == WORD_NAMESPACE

      case node.name
      when "sectPr"
        true
      when "pageBreakBefore"
        !%w[0 false off].include?(values(node, "@w:val").first)
      when "br"
        values(node, "@w:type").first == "page"
      end
    end

    def control_name(node)
      %w[tag alias id].each do |property|
        name = values(node, "w:#{property}/@w:val").first
        return name if name && !name.empty?
      end
      "unnamed content control"
    end

    def section_differences(golden)
      missing_items(golden.sections, sections).map do |_, index|
        "Missing section: #{index + 1}"
      end + missing_items(sections, golden.sections).map do |_, index|
        "Extra section: #{index + 1}"
      end
    end

    def numbering_differences(golden)
      # Require every golden ID, but allow extra restarts of known definitions.
      missing = golden.numbering.to_a - numbering.to_a
      missing.map do |name, _|
        "Missing numbering definition: #{name}"
      end + extra_numbering_definitions(golden)
    end

    def extra_numbering_definitions(golden)
      actual = numbering.invert
      (actual.keys - golden.numbering.values).map do |definition|
        "Extra numbering definition: #{actual.fetch(definition)}"
      end
    end

    def style_differences(golden)
      item_differences(style_usage.keys, golden.style_usage.keys, "style")
    end

    def item_differences(actual, expected, label)
      missing = missing_items(expected, actual).map do |item, _|
        name = block_given? ? yield(item) : item
        "Missing #{label}: #{name}"
      end
      extra = missing_items(actual, expected).map do |item, _|
        name = block_given? ? yield(item) : item
        "Extra #{label}: #{name}"
      end
      missing + extra
    end

    # Multiset subtraction preserves repeated sections and repeated fields.
    def missing_items(expected, actual)
      remaining = actual.dup
      expected.each_with_index.reject do |item, _|
        index = remaining.index(item)
        remaining.delete_at(index) if index
        index
      end
    end
  end
end
