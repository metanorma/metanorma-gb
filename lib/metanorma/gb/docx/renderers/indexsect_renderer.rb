# frozen_string_literal: true

require "yaml"
require "metanorma/iso/docx"
require "metanorma/iso/document"
require_relative "../../presentation/set2025"

module Metanorma
  module Gb
    module Docx
      module Renderers
        # The presentation step already sorted these entries; only consecutive
        # first-letter boundaries belong to the DOCX renderer.
        class IndexGroups
          attr_reader :title, :groups

          def initialize(section)
            @title = section.at_xpath("./*[local-name()='fmt-title']")
            entries = section.xpath(
              "./*[local-name()='ul']/*[local-name()='li']",
            )
            @groups = entries.chunk do |entry|
              letter(entry)
            end.map do |key, nodes|
              { letter: key, entries: nodes }
            end
          end

          private

          def letter(entry)
            entry.text.strip[0].to_s.upcase.unicode_normalize(:nfd).gsub(
              /\p{Mn}/, ""
            )
          end
        end

        class IndexsectRenderer
          DATA_DIR = File.expand_path("../../../../../data/gb", __dir__).freeze

          def initialize(inline_renderer:, context:,
                         template: Presentation::Set2025.template_for)
            @inline_renderer = inline_renderer
            @context = context
            @constructs = load_data("style_mapping").fetch("constructs")
            @styles = load_data("style_inventory").fetch("templates")
              .find { |entry| entry.fetch("file") == template.file }
              .fetch("styles")
          end

          def render(section, doc)
            index = IndexGroups.new(section)
            if index.title
              render_nodes(index.title.children, "indexsect/title",
                           doc)
            end
            index.groups.each { |group| render_group(group, doc) }
          end

          private

          def render_group(group, doc)
            para = paragraph("indexsect/letter")
            para << Uniword::Builder::RunBuilder.new.text(group.fetch(:letter))
            doc << para
            group.fetch(:entries).each { |entry| render_entry(entry, doc) }
          end

          def load_data(name)
            YAML.safe_load_file(File.join(DATA_DIR, "#{name}.yml"))
          end

          def paragraph(key)
            name = @constructs.key(key)
            style = @styles.find do |item|
              item.fetch("name") == name && item.fetch("type") == "paragraph"
            end
            para = Uniword::Builder::ParagraphBuilder.new
            para.style = style.fetch("id") if style
            para
          end

          def render_entry(entry, doc)
            render_nodes(entry.children.reject { |node| node.name == "ul" },
                         "indexsect/index", doc)
            nested = entry.xpath("./*[local-name()='ul']/*[local-name()='li']")
            nested.each do |child|
              render_entry(child, doc)
            end
          end

          def render_nodes(nodes, key, doc)
            para = paragraph(key)
            nodes.each { |node| render_node(node, para) }
            doc << para
          end

          def render_node(node, para)
            if node.name == "xref" && node["pagenumber"] == "true"
              target = @context.bookmark_name(node["target"])
              para << Uniword::Wordprocessingml::SimpleField.new(
                instr: " PAGEREF #{target} \\h ",
              )
            else
              render_inline(node, para)
            end
          end

          def render_inline(node, para)
            model = Metanorma::Document::Components::Paragraphs::ParagraphBlock
            content = Lutaml::Model::AdapterScope.with(xml: :nokogiri) do
              model.from_xml("<p>#{node.to_xml}</p>")
            end
            @inline_renderer.render(content, para)
          end
        end
      end
    end
  end
end
