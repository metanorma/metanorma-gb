# frozen_string_literal: true

require "yaml"
require_relative "../../../isodoc/gb/set2025"

module Metanorma
  module Gb
    module Set2025
      # Consumes metadata already resolved by front.rb. Prefix markers must
      # never override an explicit scope or mandate here.
      class Router
        INVENTORY_PATH = File.expand_path(
          "../../../../data/gb/style_inventory.yml", __dir__
        ).freeze
        SCOPE_ALIASES = { "professional" => "sector",
                          "social-group" => "group" }.freeze
        DESIGNATIONS = {
          "national" => "中华人民共和国国家标准",
          "guidance" => "中华人民共和国国家标准化指导性技术文件",
          "local" => "地方标准",
          "sector" => "中华人民共和国　　行业标准",
          "enterprise" => "企业标准",
          "group" => "团体标准",
        }.freeze

        attr_reader :template, :gbprefix

        def initialize(gbscope: nil, gbmandate: nil, gbprefix: nil)
          @gbprefix = gbprefix
          key = template_key(gbscope || "national", gbmandate || "mandatory")
          @template = YAML.safe_load_file(INVENTORY_PATH).fetch("templates")
            .find { |entry| entry.fetch("key") == key }
          @template or raise KeyError,
                             "SET 2025 inventory has no template #{key}"
        end

        def designation
          DESIGNATIONS.fetch(template.fetch("key"))
        end

        def style_id(name)
          style = template.fetch("styles")
            .find { |entry| entry.fetch("name") == name }
          style or raise KeyError, "SET 2025 #{template.fetch('key')} " \
                                   "has no style #{name.inspect}"
          style.fetch("id")
        end

        private

        def template_key(scope, mandate)
          if %w[mandatory recommended guidelines].include?(mandate)
            route = route_for(SCOPE_ALIASES.fetch(scope, scope), mandate)
          end
          route or raise ArgumentError,
                         "No SET 2025 template for gbscope=#{scope.inspect}, " \
                         "gbmandate=#{mandate.inspect}"
          route.key
        end

        def route_for(scope, mandate)
          candidates = IsoDoc::Gb::Set2025::TEMPLATES
            .select { |entry| entry.gbscope == scope }
          candidates.find { |entry| entry.gbmandate == mandate } ||
            candidates.find { |entry| entry.gbmandate.nil? }
        end
      end
    end
  end
end
