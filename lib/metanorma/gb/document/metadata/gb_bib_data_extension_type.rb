# frozen_string_literal: true

module Metanorma
  module Gb::Document
    module Metadata
      class GbType < Lutaml::Model::Serializable
        attribute :gbscope, :string
        attribute :gbprefix, :string
        attribute :gbmandate, :string
        attribute :gbtopic, :string

        xml do
          root "gbtype"
          map_element "gbscope", to: :gbscope
          map_element "gbprefix", to: :gbprefix
          map_element "gbmandate", to: :gbmandate
          map_element "gbtopic", to: :gbtopic
        end
      end

      class GbBibDataExtensionType < Metanorma::IsoDocument::Metadata::IsoBibDataExtensionType
        attribute :gbtype, GbType
        attribute :gbcommittee, GbCommittee, collection: true
        attribute :ccs, :string, collection: true
        attribute :plannumber, :string
        attribute :security_classification, :string
        attribute :draft_category, :string

        xml do
          element "ext"
          map_element "gbtype", to: :gbtype
          map_element "gbcommittee", to: :gbcommittee
          map_element "ccs", to: :ccs
          map_element "plannumber", to: :plannumber
          map_element "security-classification", to: :security_classification
          map_element "draftcategory", to: :draft_category
        end
      end
    end
  end
end
