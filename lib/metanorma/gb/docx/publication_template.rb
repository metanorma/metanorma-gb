# frozen_string_literal: true

require "zip"
require "moxml"
require_relative "cover_form"

module Metanorma
  module Gb
    module Docx
      # Uniword rebuilds the body and drops legacy forms and unused images.
      # Join its rendered content to the original Word cover and section layout.
      class PublicationTemplate
        DOCUMENT = "word/document.xml"
        RELS = "word/_rels/document.xml.rels"
        TYPES = "[Content_Types].xml"
        NUMBERING = "word/numbering.xml"

        def initialize(path, fields, body_style)
          @body_style = body_style
          @path = path
          @form = CoverForm.new(fields)
        end

        def apply(path)
          Zip::File.open(@path) do |template|
            Zip::File.open(path) do |output|
              assemble(template, output)
              restore_numbering(template, output)
            end
          end
        end

        private

        def read(zip, part)
          Moxml.new.parse(zip.read(part), strict: true)
        end

        def write(zip, part, xml)
          zip.get_output_stream(part) do |stream|
            stream.write(xml.to_xml(indent: 0))
          end
        end

        def assemble(template, output)
          document = read(template, DOCUMENT)
          body = document.at_xpath("//w:body")
          boundary = body.at_xpath("w:p[w:pPr/w:sectPr]")
          boundary.xpath("following-sibling::*[not(self::w:sectPr)]").remove
          style_cover_spacers(body)
          @form.fill(body)
          restore_images(template, output, body)
          insert_content(body, read(output, DOCUMENT))
          write(output, DOCUMENT, document)
        end

        # These paragraphs enter after the adapter styles generated breaks.
        def style_cover_spacers(body)
          body.xpath(".//w:p/w:pPr[not(w:pStyle)]").each do |properties|
            properties.add_first_child("<w:pStyle/>")
            properties.at_xpath("./w:pStyle")["w:val"] = @body_style
          end
        end

        def insert_content(body, generated)
          renumber_bookmarks(body, generated)
          section = body.at_xpath("w:sectPr")
          generated.xpath("//w:body/*[not(self::w:sectPr)]").each do |node|
            section.add_previous_sibling(node)
          end
        end

        # Keep Word's paired bookmark IDs distinct across the two documents.
        def renumber_bookmarks(body, generated)
          offset = body.xpath(".//w:bookmarkStart/@w:id").map do |id|
            id.value.to_i
          end.max.to_i + 1
          generated.xpath("//w:bookmarkStart | //w:bookmarkEnd").each do |mark|
            mark["w:id"] = (mark["w:id"].to_i + offset).to_s
          end
        end

        def restore_images(template, output, body)
          rels = read(output, RELS)
          types = read(output, TYPES)
          source_types = read(template, TYPES)
          each_image(template, body) do |rel|
            copy_image(template, output, rel)
            add_content_type(types, source_types, rel["Target"])
            rels.root.add_child(rel)
          end
          write(output, RELS, rels)
          write(output, TYPES, types)
        end

        # The relationship attributes that reference a package part, keyed by
        # the id they point at. Read through the element attribute API: Moxml
        # answers a wildcard attribute XPath (".//@r:*") as unwrapped engine
        # attributes, which cannot be rewritten in place.
        def image_references(body)
          [body, *body.xpath(".//*")]
            .flat_map(&:attribute_nodes)
            .select { |attribute| attribute.namespace&.prefix == "r" }
            .group_by(&:value)
        end

        def each_image(template, body)
          references = image_references(body)
          xpath = "//*[contains(@Type, '/image')]"
          read(template, RELS).xpath(xpath).each do |rel|
            attributes = references[rel["Id"]]
            next unless attributes

            id = "cover#{rel['Id']}"
            rel["Id"] = id
            attributes.each { |attr| attr.value = id }
            yield rel
          end
        end

        def copy_image(template, output, rel)
          target = rel["Target"]
          rel["Target"] = "media/cover-#{File.basename(target)}"
          output.get_output_stream("word/#{rel['Target']}") do |stream|
            stream.write(template.read("word/#{target}"))
          end
        end

        def add_content_type(types, source_types, target)
          extension = File.extname(target).delete_prefix(".")
          xpath = "./*[local-name()='Default' and @Extension='#{extension}']"
          return if types.root.at_xpath(xpath)

          types.root.add_first_child(source_types.root.at_xpath(xpath).dup)
        end

        # Word extensions in abstract definitions do not round-trip through
        # Uniword. Keep generated list instances, including any new restarts.
        def restore_numbering(template, output)
          numbering = read(output, NUMBERING)
          read(template, NUMBERING).xpath("//w:abstractNum").each do |node|
            id = node["w:abstractNumId"]
            path = "//w:abstractNum[@w:abstractNumId='#{id}']"
            numbering.at_xpath(path).replace(node)
          end
          write(output, NUMBERING, numbering)
        end
      end
    end
  end
end
