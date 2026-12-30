# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      # Use ISO's cached entries and bookmark targets, with the TCS heading
      # styles in the field Word uses to regenerate the contents.
      class TocBuilder < IsoDoc::Iso::Docx::TocBuilder
        TCS_FIELD = ' TOC \h \z \t "前言、引言标题,1,章标题,1,一级条标题,2,' \
                    '二级条标题,3,附录标识,1,参考文献、索引标题,1" '
        SECTION_ATTRS = %i[clause terms definitions references].freeze
        private_constant :SECTION_ATTRS

        include Renderers::DisplayOrder

        private

        # Entries take their order from the body renderers. ISO lists every
        # preface clause last and sorts unranked sections after ranked ones.
        def add_preface_entries(entries, preface)
          renderer = Renderers::Preface.new(
            resolver: @resolver, context: @context,
            inline_renderer: @inline, walker: nil
          )
          renderer.entries(preface).each do |attr, child|
            case attr
            when :foreword, :introduction then entries << build_entry(child, 1)
            when :clause then add_clause_entries(entries, child, 1)
            end
          end
        end

        def add_section_entries(entries, sections)
          section_children(sections).each do |node|
            add_clause_entries(entries, node, 1)
          end
        end

        # Order all children before picking the sections: a ranked paragraph
        # takes part in the body's order too.
        def section_children(node)
          return super unless display_ordered?(node) && ordered?(node)

          sections = SECTION_ATTRS.flat_map do |attr|
            attribute_collection(node, attr)
          end
          displayed_children(node).select do |child|
            sections.any? { |section| section.equal?(child) }
          end
        end

        def display_ordered?(node)
          node.is_a?(Model::Sections::Body) ||
            node.is_a?(Model::Sections::Bibliography)
        end

        def contents_title(model)
          clause = Array(model.preface&.clause).find do |node|
            toc_clause?(node)
          end
          section_heading(clause) if clause
        end

        def render_toc_heading(model, doc)
          doc.paragraph do |para|
            para.style = @resolver.paragraph_style(:toc_title)
            if (title = contents_title(model))
              @inline.with_heading_annotations_suppressed do
                @inline.render(title, para)
              end
            else
              para << "目次"
            end
          end
        end

        def toc_style(_level)
          @resolver.paragraph_style(:toc_entry)
        end

        def instr_text_run(text)
          super(text == TOC_FIELD_INSTRUCTION ? TCS_FIELD : text)
        end
      end
    end
  end
end
