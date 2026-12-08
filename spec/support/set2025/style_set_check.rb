module Set2025
  class StyleSetCheck
    def self.violations(package, allowed_styles)
      used_styles = (package.paragraph_styles + package.run_styles).uniq
      foreign = used_styles - allowed_styles.to_a
      missing = used_styles - package.defined_styles

      foreign.map { |style| "Foreign style: #{style}" } +
        missing.map { |style| "Missing style definition: #{style}" }
    end
  end
end
