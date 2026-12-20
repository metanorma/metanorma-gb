require_relative "./gb/processor"

module Metanorma
  module Gb
    autoload :Registers, "#{__dir__}/gb/registers"
    autoload :Scopes, "#{__dir__}/gb/scopes"
    autoload :CitationStyle, "#{__dir__}/gb/citation_style"
  end
end

require_relative "gb/document"
