# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        autoload :Base, "#{__dir__}/renderers/base"
        autoload :Registry, "#{__dir__}/renderers/registry"
        autoload :Clause, "#{__dir__}/renderers/clause"
        autoload :Paragraph, "#{__dir__}/renderers/paragraph"
        autoload :Sections, "#{__dir__}/renderers/sections"
      end
    end
  end
end
