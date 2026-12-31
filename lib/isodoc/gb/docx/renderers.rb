# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        autoload :Base, "#{__dir__}/renderers/base"
        autoload :Registry, "#{__dir__}/renderers/registry"
        autoload :Clause, "#{__dir__}/renderers/clause"
        autoload :Paragraph, "#{__dir__}/renderers/paragraph"
        autoload :Preface, "#{__dir__}/renderers/sections"
        autoload :DisplayOrder, "#{__dir__}/renderers/sections"
        autoload :Sections, "#{__dir__}/renderers/sections"
        autoload :Terms, "#{__dir__}/renderers/terms"
        autoload :Term, "#{__dir__}/renderers/terms"
        autoload :Definitions, "#{__dir__}/renderers/terms"
        autoload :DefinitionList, "#{__dir__}/renderers/terms"
        autoload :Note, "#{__dir__}/renderers/blocks"
        autoload :Example, "#{__dir__}/renderers/blocks"
        autoload :Formula, "#{__dir__}/renderers/formula"
        autoload :Quote, "#{__dir__}/renderers/blocks"
        autoload :Admonition, "#{__dir__}/renderers/blocks"
        autoload :References, "#{__dir__}/renderers/blocks"
        autoload :BibliographyEntry, "#{__dir__}/renderers/blocks"
        autoload :OrderedList, "#{__dir__}/renderers/order"
        autoload :UnorderedList, "#{__dir__}/renderers/order"
        autoload :Table, "#{__dir__}/renderers/table"
        autoload :Figure, "#{__dir__}/renderers/table"
        autoload :Sourcecode, "#{__dir__}/renderers/table"
      end
    end
  end
end
