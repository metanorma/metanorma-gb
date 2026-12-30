# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # ISO preserves source order. GB places the introduction after
        # all forewords, including when the source supplies it first.
        class Preface < IsoDoc::Iso::Docx::PrefaceRenderer
          private

          def ordered_children(preface)
            children = super
            intro = children.index { |key, _| key == :introduction }
            last = children.rindex { |key, _| key == :foreword }
            return children unless intro && last && intro < last

            children.insert(last, children.delete_at(intro))
          end
        end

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
