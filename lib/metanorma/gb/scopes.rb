# frozen_string_literal: true

module Metanorma
  module Gb
    # The kinds of standard by who issues them. 团体标准 (T/) are group
    # standards; the spellings earlier documents used for that scope
    # normalize to it.
    module Scopes
      GROUP = "group"
      LEGACY_GROUP = "social-group"
      GROUP_ALIASES = { "social" => GROUP, LEGACY_GROUP => GROUP }.freeze

      def self.normalize(scope)
        GROUP_ALIASES[scope] || scope
      end

      # gb-agencies still names the group scope by its earlier spelling
      def self.agencies(scope)
        scope == GROUP ? LEGACY_GROUP : scope
      end
    end
  end
end
