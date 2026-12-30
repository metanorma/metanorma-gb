# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # ISO preserves source order. GB places the introduction after
        # all forewords, including when the source supplies it first.
        class Preface < IsoDoc::Iso::Docx::PrefaceRenderer
          # [attribute, child] pairs in rendering order, for the contents.
          def entries(preface)
            ordered_children(preface)
          end

          private

          # ISO drops a preface clause's title, which the contents lists.
          def render_section_body(section, doc)
            return super unless section.fmt_title || section.title

            render_titled_section(section, doc, :introduction)
          end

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
        # and other unranked blocks in their original positions. The body and
        # the contents share this order.
        module DisplayOrder
          private

          def displayed_children(sections)
            children = each_ordered_element(sections).filter_map do |type, node|
              node if type == :element
            end
            display_order(children)
          end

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

        class Sections
          include Base
          include DisplayOrder

          def render(sections, doc)
            return @walker.walk(sections, doc) unless ordered?(sections)

            displayed_children(sections).each do |node|
              @walker.dispatch(node, doc)
            end
          end
        end
      end
    end
  end
end
