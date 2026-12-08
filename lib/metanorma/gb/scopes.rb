# frozen_string_literal: true

module Metanorma
  module Gb
    # The kinds of standard by who issues them; 团体标准 (T/) are group
    # standards.
    module Scopes
      NATIONAL = "national"
      SECTOR = "sector"
      PROFESSIONAL = "professional"
      LOCAL = "local"
      ENTERPRISE = "enterprise"
      GROUP = "group"

      ALL = [NATIONAL, SECTOR, PROFESSIONAL, LOCAL, ENTERPRISE, GROUP].freeze
    end
  end
end
