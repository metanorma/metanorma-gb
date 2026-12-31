# frozen_string_literal: true

require "uniword"
require "metanorma-iso"
require_relative "docx/numbering"

module Metanorma
  module Gb
    module Docx
      autoload :Model, "#{__dir__}/docx/model"
      autoload :Adapter, "#{__dir__}/docx/adapter"
      autoload :StyleMapping, "#{__dir__}/docx/style_mapping"
      autoload :StyleResolver, "#{__dir__}/docx/style_resolver"
      autoload :CoverRenderer, "#{__dir__}/docx/cover_renderer"
      autoload :BodyRenderer, "#{__dir__}/docx/body_renderer"
      autoload :InlineRenderer, "#{__dir__}/docx/inline_renderer"
      autoload :SectionManager, "#{__dir__}/docx/section_manager"
      autoload :Walker, "#{__dir__}/docx/walker"
      autoload :Renderers, "#{__dir__}/docx/renderers"
      autoload :Errors, "#{__dir__}/docx/errors"
    end
  end
end
