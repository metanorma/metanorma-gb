require_relative "docx_package"

module Set2025
  class NextStyleChain
    # Each style maps to a successor ID, an array of IDs, or nil for no w:next.
    def self.violations(path, chain)
      package = DocxPackage.new(path)
      paragraph_violations(package.paragraph_sequence, chain) +
        declaration_violations(package.next_styles_by_id, chain)
    end

    def self.paragraph_violations(sequence, chain)
      styles = sequence.map { |style| style || "Normal" }
      styles.each_with_index.filter_map do |style, index|
        # A nil successor leaves the following paragraph unrestricted.
        allowed = Array(chain[style])
        following = styles.fetch(index + 1, "(end of document)")
        next if allowed.empty? || allowed.include?(following)

        "Paragraph #{index + 1} (#{style}): expected next style " \
          "#{allowed.join(' or ')}, found #{following}"
      end
    end

    def self.declaration_violations(declarations, chain)
      chain.filter_map do |style, successors|
        declared = declarations[style]
        if successors.nil?
          next if declared.nil?

          next "Style #{style}: expected no w:next, found #{declared}"
        end

        allowed = Array(successors)
        next if allowed.include?(declared)

        "Style #{style}: expected w:next #{allowed.join(' or ')}, " \
          "found #{declared || '(missing)'}"
      end
    end

    private_class_method :paragraph_violations, :declaration_violations
  end
end
