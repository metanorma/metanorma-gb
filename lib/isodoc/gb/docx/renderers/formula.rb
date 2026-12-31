# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        class Formula < IsoDoc::Iso::Docx::FormulaRenderer
          def initialize(resolver:, inline_renderer:, **)
            super(resolver, inline_renderer, **)
          end

          private

          # The first TCS tab centres the equation. ISO appends the second
          # tab and the presentation label at the dotted right tab stop.
          def render_body(formula, doc)
            para = Uniword::Builder::ParagraphBuilder.new
            para.style = @resolver.paragraph_style(formula_style(formula))
            para << Uniword::Wordprocessingml::Run.new(
              tab: Uniword::Wordprocessingml::Tab.new,
            )
            append_equation(formula, para)
            append_formula_name(formula, para)
            bookmark_paragraph(formula, para.model)
            doc << para
          end

          def formula_style(formula)
            return :formula unless @context.in_annex

            formula.fmt_name ? :annex_formula_number : :annex_formula
          end

          def append_equation(formula, para)
            mathml = extract_mathml(formula)
            equation = convert_to_omml_para(mathml) if mathml
            return para << equation if equation

            append_text_stem(formula.fmt_stem || formula.stem, para)
          end

          # AsciiMath has its own value attribute, while a bare stem can
          # carry its text only in the ordered XML content.
          def append_text_stem(stem, para)
            return unless stem

            text = @inline.stem_fallback_text(stem)
            text.empty? ? @inline.render(stem, para) : para << text
          end
        end
      end
    end
  end
end
