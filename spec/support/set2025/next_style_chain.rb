require "nokogiri"
require "zip"

module Set2025
  class NextStyleChain
    NAMESPACES = { "w" =>
      "http://schemas.openxmlformats.org/wordprocessingml/2006/main" }.freeze

    # The chain maps style IDs to a single allowed successor or an array of IDs.
    def self.violations(path, chain)
      Zip::File.open(path) do |zip|
        document = read_xml(zip, "word/document.xml")
        styles = read_xml(zip, "word/styles.xml")
        paragraph_violations(paragraph_sequence(document), chain) +
          declaration_violations(next_styles(styles), chain)
      end
    end

    def self.read_xml(zip, part)
      Nokogiri::XML(zip.read(part)) { |config| config.strict.nonet }
    end

    def self.paragraph_sequence(document)
      document.xpath("/w:document/w:body//w:p", NAMESPACES).map do |paragraph|
        paragraph.at_xpath("w:pPr/w:pStyle/@w:val", NAMESPACES)&.value
      end
    end

    def self.next_styles(styles)
      styles.xpath("/w:styles/w:style[@w:styleId]", NAMESPACES).to_h do |style|
        id = style.at_xpath("@w:styleId", NAMESPACES).value
        [id, style.at_xpath("w:next/@w:val", NAMESPACES)&.value]
      end
    end

    def self.paragraph_violations(sequence, chain)
      styles = sequence.map { |style| style || "Normal" }
      styles.each_with_index.filter_map do |style, index|
        allowed = Array(chain[style])
        following = styles.fetch(index + 1, "(end of document)")
        next if allowed.empty? || allowed.include?(following)

        "Paragraph #{index + 1} (#{style}): expected next style " \
          "#{allowed.join(' or ')}, found #{following}"
      end
    end

    def self.declaration_violations(declarations, chain)
      chain.filter_map do |style, successors|
        allowed = Array(successors)
        declared = declarations[style]
        next if allowed.include?(declared)

        "Style #{style}: expected w:next #{allowed.join(' or ')}, " \
          "found #{declared || '(missing)'}"
      end
    end

    private_class_method :read_xml, :paragraph_sequence, :next_styles,
                         :paragraph_violations, :declaration_violations
  end
end
