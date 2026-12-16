require "yaml"
require_relative "docx_package"

module Set2025
  class NextStyleChain
    # Each style maps to a successor ID, an array of IDs, or nil for no w:next.
    def self.violations(path, chain)
      package = DocxPackage.new(path)
      paragraph_violations(package, chain) +
        declaration_violations(package.next_styles_by_id, chain)
    end

    def self.paragraph_violations(package, chain)
      headings = heading_levels(package)
      styles = package.paragraph_sequence.map { |style| style || "Normal" }
      check_paragraphs(styles, chain, headings)
    end

    def self.check_paragraphs(styles, chain, headings)
      styles.each_with_index.filter_map do |style, index|
        # A nil successor leaves the following paragraph unrestricted.
        allowed = Array(chain[style])
        following = styles.fetch(index + 1, "(end of document)")
        next if allowed.empty? || allowed.include?(following)
        next if child_heading?(headings[style], headings[following])

        "Paragraph #{index + 1} (#{style}): expected next style " \
          "#{allowed.join(' or ')}, found #{following}"
      end
    end

    # w:next is Word's default after Enter, not a ban on nested headings.
    # Resolve semantic levels by name because template style IDs vary.
    def self.heading_levels(package)
      path = File.expand_path("../../../data/gb/style_mapping.yml", __dir__)
      mapping = YAML.safe_load_file(path).fetch("constructs")
      package.style_names_by_id.transform_values do |name|
        construct = mapping[name]
        match = /\A((?:annex\/|introduction\/)?clause)\/title\[(\d+)\]\z/
          .match(construct.to_s)
        [match[1], match[2].to_i] if match
      end
    end

    def self.child_heading?(parent, child)
      parent && child && parent[0] == child[0] && child[1] == parent[1] + 1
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

    private_class_method :paragraph_violations, :declaration_violations,
                         :heading_levels, :child_heading?, :check_paragraphs
  end
end
