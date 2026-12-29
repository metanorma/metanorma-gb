# frozen_string_literal: true

require "yaml"

module IsoDoc
  module Gb
    module Docx
      # Manage TCS body paragraphs and SET 2025 section properties.
      class SectionManager
        WORD_NAMESPACE = "http://schemas.openxmlformats.org/wordprocessingml/2006/main"
        NS = { "w" => WORD_NAMESPACE }.freeze
        INVENTORY = File.expand_path("../../../../data/gb/sections.yml",
                                     __dir__)

        # ISO inserts unstyled page breaks between sections. Supply the TCS
        # default only within this body, leaving earlier cover content alone.
        def self.with_body_style(doc, style)
          paragraphs = doc.model.body.paragraphs
          start = paragraphs.size
          yield
          paragraphs.drop(start).each do |paragraph|
            next if paragraph.style

            paragraph.properties ||=
              Uniword::Wordprocessingml::ParagraphProperties.new
            paragraph.properties.style = style
          end
        end

        def initialize(template_key)
          templates = YAML.safe_load_file(INVENTORY).fetch("templates")
          template = templates.find do |entry|
            entry.fetch("key") == template_key
          end
          unless template
            raise ArgumentError,
                  "Unknown SET 2025 template: #{template_key.inspect}"
          end

          @cover, @body = template.fetch("sections")
        end

        # The last front paragraph must already be a direct child of the body.
        def apply(body, last_front_paragraph)
          paragraph_properties = last_front_paragraph.at_xpath("w:pPr", NS)
          unless paragraph_properties
            paragraph_properties = word_node(last_front_paragraph, "pPr")
            last_front_paragraph.prepend_child(paragraph_properties)
          end

          change = paragraph_properties.at_xpath("w:pPrChange", NS)
          write_section(paragraph_properties, @cover, before: change)
          write_section(body, @body)
        end

        private

        def write_section(parent, properties, before: nil)
          parent.xpath("w:sectPr", NS).remove
          section = word_node(parent, "sectPr")
          if before
            before.add_previous_sibling(section)
          else
            parent.add_child(section)
          end
          populate_section(section, properties)
        end

        def populate_section(section, properties)
          type = properties.fetch("type")
          add_property(section, "type", { "val" => type }) if type
          %w[pgSz pgMar pgNumType].each do |name|
            attributes = properties.fetch(name)
            add_property(section, name, attributes) if attributes
          end
          add_property(section, "titlePg", {}) if properties.fetch("titlePg")
        end

        def add_property(parent, name, attributes)
          node = word_node(parent, name)
          parent.add_child(node)
          prefix = node.namespace.prefix
          unless prefix
            prefix = "w"
            node.add_namespace_definition(prefix, WORD_NAMESPACE)
          end
          attributes.each { |key, value| node["#{prefix}:#{key}"] = value }
        end

        def word_node(parent, name)
          parent.document.create_element(name).tap do |node|
            node.namespace = parent.namespace
          end
        end
      end
    end
  end
end
