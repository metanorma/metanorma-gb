# frozen_string_literal: true

require_relative "../../../metanorma/gb/document"

module IsoDoc
  module Gb
    module Docx
      module Model
        autoload :Namespace, "#{__dir__}/model/namespace"
        autoload :Root, "#{__dir__}/model/root"
        autoload :Cover, "#{__dir__}/model/cover"
        autoload :Sections, "#{__dir__}/model/sections"
      end
    end
  end
end
