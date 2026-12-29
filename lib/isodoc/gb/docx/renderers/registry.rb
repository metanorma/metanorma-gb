# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        class Registry < IsoDoc::Iso::Docx::Renderers::Registry
          def register_body(**)
            register(Model::Root, BodyRenderer.new(**))
            register(Model::Sections::Preface,
                     IsoDoc::Iso::Docx::PrefaceRenderer.new(**))
            register(Model::Sections::Body, Sections.new(**))
            register(Model::Sections::Annex,
                     IsoDoc::Iso::Docx::Renderers::AnnexRenderer.new(**))
            register(Metanorma::Iso::Document::Sections::IsoClauseSection,
                     Clause.new(**))
            register(Metanorma::Document::Components::Paragraphs::ParagraphBlock,
                     Paragraph.new(**))
          end
        end
      end
    end
  end
end
