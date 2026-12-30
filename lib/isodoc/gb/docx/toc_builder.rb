# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      # Use ISO's cached entries and bookmark targets, with the TCS heading
      # styles in the field Word uses to regenerate the contents.
      class TocBuilder < IsoDoc::Iso::Docx::TocBuilder
        TCS_FIELD = ' TOC \h \z \t "前言、引言标题,1,章标题,1,一级条标题,2,' \
                    '二级条标题,3,附录标识,1,参考文献、索引标题,1" '

        private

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
