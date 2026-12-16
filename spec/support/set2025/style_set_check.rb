module Set2025
  class StyleSetCheck
    # styles.config lists the editor's styles, but omits these header and cover
    # styles used in the six official data/gb/templates/set2025 templates.
    # Keep this supplement explicit: a definition in the checked package alone
    # must never make an arbitrary style acceptable.
    TEMPLATE_STYLES = %w[
      header 标准称谓 标准标志 标准文件_文件编号 标准文件_替换文件编号
      标准文件_文件名称 封面标准英文名称 其他发布日期 其他实施日期
      其他发布部门 发布
    ].freeze

    def self.violations(package, allowed_styles)
      used_styles = (package.paragraph_styles + package.run_styles).uniq
      foreign = foreign_styles(used_styles, package.style_names_by_id,
                               allowed_styles)
      missing = used_styles - package.defined_styles

      foreign.map { |style| "Foreign style: #{style}" } +
        missing.map { |style| "Missing style definition: #{style}" } +
        unstyled_paragraphs(package)
    end

    def self.unstyled_paragraphs(package)
      package.paragraph_sequence.each_with_index.filter_map do |style, index|
        "Missing paragraph style: paragraph #{index + 1}" if style.nil?
      end
    end
    private_class_method :unstyled_paragraphs

    def self.foreign_styles(used_styles, names_by_id, allowed_styles)
      names = used_styles.map { |id| names_by_id[id] || id }
      names.uniq - allowed_styles.to_a - TEMPLATE_STYLES
    end
    private_class_method :foreign_styles
  end
end
