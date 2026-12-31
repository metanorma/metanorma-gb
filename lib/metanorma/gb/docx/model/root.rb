# frozen_string_literal: true

module Metanorma
  module Gb
    module Docx
      module Model
        class Root < Lutaml::Model::Serializable
          def self.lutaml_default_register
            :iso_document
          end

          attribute :cover, Cover
          attribute :preface, Sections::Preface
          attribute :sections, Sections::Body
          attribute :annex, Sections::Annex, collection: true
          attribute :bibliography, Sections::Bibliography

          xml do
            element "metanorma"
            namespace Namespace

            map_element "bibdata", to: :cover
            map_element "preface", to: :preface
            map_element "sections", to: :sections
            map_element "annex", to: :annex
            map_element "bibliography", to: :bibliography
          end
        end
      end
    end
  end
end
