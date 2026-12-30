# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # Presentation XML can put normative references after later chapters.
        # Only reorder children with displayorder, leaving loose paragraphs
        # and other unranked blocks in their original positions.
        class Sections
          include Base

          def render(sections, doc)
            return @walker.walk(sections, doc) unless ordered?(sections)

            children = each_ordered_element(sections).filter_map do |type, node|
              node if type == :element
            end
            display_order(children).each { |node| @walker.dispatch(node, doc) }
          end

          private

          def display_order(children)
            ranked = children.select do |node|
              attribute_value(node, :displayorder)
            end
            ordered = ranked.sort_by.with_index do |node, index|
              [node.displayorder, index]
            end.each
            children.map do |node|
              attribute_value(node, :displayorder) ? ordered.next : node
            end
          end
        end
      end
    end
  end
end
