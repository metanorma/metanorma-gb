require_relative "gb/processor"

module Metanorma
  module Gb
    module Cover
      autoload :Fields, "metanorma/gb/cover/fields"
    end

    autoload :Registers, "metanorma/gb/registers"
    autoload :Scopes, "metanorma/gb/scopes"
    autoload :CitationStyle, "metanorma/gb/citation_style"

    module Set2025
      autoload :Router, "metanorma/gb/set2025/router"
      autoload :CoverRenderer, "metanorma/gb/set2025/cover_renderer"
    end
  end
end

require "metanorma/gb/document"
