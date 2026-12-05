require_relative "./gb/processor"

module Metanorma
  module Gb
    autoload :Registers, "metanorma/gb/registers"
    autoload :Scopes, "metanorma/gb/scopes"
    autoload :Agencies, "metanorma/gb/agencies"
    autoload :CitationStyle, "metanorma/gb/citation_style"
  end
end

require "metanorma/gb/document"
