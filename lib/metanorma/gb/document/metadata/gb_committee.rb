# frozen_string_literal: true

module Metanorma
  module Gb::Document
    module Metadata
      class GbCommittee < Lutaml::Model::Serializable
        attribute :type, :string
        attribute :language, :string
        attribute :content, :string

        xml do
          root "gbcommittee"
          map_attribute "type", to: :type
          map_attribute "language", to: :language
          map_content to: :content
        end
      end
    end
  end
end
