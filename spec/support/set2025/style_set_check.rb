module Set2025
  class StyleSetCheck
    def self.violations(package, allowed_styles)
      used_styles = (package.paragraph_styles + package.run_styles).uniq
      foreign = foreign_styles(used_styles, package.style_names_by_id,
                               allowed_styles)
      missing = used_styles - package.defined_styles

      foreign.map { |style| "Foreign style: #{style}" } +
        missing.map { |style| "Missing style definition: #{style}" }
    end

    def self.foreign_styles(used_styles, names_by_id, allowed_styles)
      names = used_styles.map { |id| names_by_id[id] || id }
      names.uniq - allowed_styles.to_a
    end
    private_class_method :foreign_styles
  end
end
