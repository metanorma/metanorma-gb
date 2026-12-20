# frozen_string_literal: true

require_relative "docx/numbering"

module IsoDoc
  module Gb
    module Docx
      autoload :Adapter, "#{__dir__}/docx/adapter"
    end
  end
end
