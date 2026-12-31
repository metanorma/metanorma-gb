# frozen_string_literal: true

require "relaton/gb"

module Metanorma
  module Gb::Document
    # The GB bibliographic record: the Relaton GB bibdata carrying the GB
    # extension fields that Metanorma's GB XML adds beyond the Relaton
    # model — the classification code spelled as the <ccs> element text,
    # the GB committee, the security classification and the draft
    # category.
    class Bibdata < ::Relaton::Gb::Bibdata
      # Relaton's Bib::Item.from_xml dispatches through the class
      # namespace; this subclass answers the Relaton GB namespace so XML
      # parsing stays on the Relaton GB models.
      def self.namespace = ::Relaton::Gb

      # The parsed record is the Relaton GB ItemData, as every Relaton
      # flavor's Bibdata attribute yields (the class's XML mapping
      # decides what the ItemData carries).
      model ::Relaton::Gb::ItemData

      # A 中国标准分类号: Metanorma GB XML spells the code as the element
      # text (<ccs>W11</ccs>), while Relaton's Bib::ICS reads nested
      # <code>/<text> children.
      class Ccs < Lutaml::Model::Serializable
        attribute :code, :string

        xml do
          root "ccs"
          map_content to: :code
        end
      end

      # The committee entry: its type and localized name.
      class Committee < Lutaml::Model::Serializable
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

      # The GB extension: the Relaton GB fields plus the Metanorma GB
      # additions and the text-spelled classification code.
      class Ext < ::Relaton::Gb::Ext
        attribute :ccs, Ccs, collection: true
        attribute :gbcommittee, Committee, collection: true
        attribute :security_classification, :string
        attribute :draft_category, :string

        # The GB <ext> carries no schema-version attribute.
        def get_schema_version = nil

        xml do
          map_element "ccs", to: :ccs
          map_element "gbcommittee", to: :gbcommittee
          map_element "security-classification", to: :security_classification
          map_element "draftcategory", to: :draft_category
        end
      end

      attribute :ext, Ext

      xml do
        map_element "ext", to: :ext
      end
    end
  end
end
