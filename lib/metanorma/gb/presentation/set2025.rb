# frozen_string_literal: true

module Metanorma
  module Gb
    module Presentation
    # Routing metadata for the six SAC SET 2025 Word templates.
    module Set2025
      TEMPLATES_DIR = File.expand_path("../../../../data/gb/templates/set2025",
                                       __dir__).freeze

      # key names the route; gbscope and gbmandate select it.
      # prefix is the document number on the template's cover.
      Template = Struct.new(:key, :file, :gbscope, :gbmandate, :prefix,
                            keyword_init: true)

      TEMPLATES = [
        Template.new(key: "national", file: "国家标准_GB-T.dotx",
                     gbscope: "national", prefix: "GB/T"),
        Template.new(key: "guidance", file: "国家标准化指导性技术文件_GB-Z.dotx",
                     gbscope: "national", gbmandate: "guidelines",
                     prefix: "GB/Z"),
        Template.new(key: "local", file: "地方标准_DB.dotx",
                     gbscope: "local", prefix: "DB"),
        Template.new(key: "sector", file: "行业标准.dotx",
                     gbscope: "sector", prefix: "sector code + /T"),
        Template.new(key: "enterprise", file: "企业标准_Q.dotx",
                     gbscope: "enterprise", prefix: "Q/ + enterprise code"),
        Template.new(key: "group", file: "团体标准_T.dotx",
                     gbscope: "group", prefix: "T/ + social-organization code"),
      ].freeze

      # A mandate only changes the template for national guidelines.
      # Missing and unrecognised scopes use the national template.
      def self.template_for(gbscope = nil, gbmandate = nil)
        candidates = TEMPLATES.select { |template| template.gbscope == gbscope }
        candidates.find { |template| template.gbmandate == gbmandate } ||
          candidates.first || TEMPLATES.first
      end
    end
  end
end
end
