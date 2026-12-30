# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        class Registry < IsoDoc::Iso::Docx::Renderers::Registry
          Components = Metanorma::Document::Components

          def register_body(**)
            register(Model::Root, BodyRenderer.new(**))
            register_sections(**)
            register(Components::Paragraphs::ParagraphBlock, Paragraph.new(**))
            register_blocks(**)
            register_bibliography(**)
          end

          private

          def register_sections(**)
            register(Model::Sections::Preface,
                     IsoDoc::Iso::Docx::PrefaceRenderer.new(**))
            register(Model::Sections::Body, Sections.new(**))
            register(Model::Sections::Annex,
                     IsoDoc::Iso::Docx::Renderers::AnnexRenderer.new(**))
            register(Metanorma::Iso::Document::Sections::IsoClauseSection,
                     Clause.new(**))
          end

          def register_blocks(**)
            register(Components::Blocks::NoteBlock, Note.new(**))
            register(Components::AncillaryBlocks::ExampleBlock, Example.new(**))
            register(Components::Lists::OrderedList, OrderedList.new(**))
            register(Components::Lists::UnorderedList, UnorderedList.new(**))
            register_captioned_blocks(**)
          end

          def register_captioned_blocks(**)
            register(Components::Tables::TableBlock, Table.new(**))
            register(Components::AncillaryBlocks::SourcecodeBlock,
                     Sourcecode.new(**))
            image = IsoDoc::Iso::Docx::Renderers::ImageRenderer.new(**)
            register(Components::AncillaryBlocks::FigureBlock,
                     Figure.new(**, image_renderer: image))
          end

          def register_bibliography(**)
            register(Model::Sections::Bibliography, Sections.new(**))
            references = References.new(**)
            register(Metanorma::Standoc::Document::Sections::StandardReferencesSection,
                     references)
            register(Components::Sections::ReferencesSection, references)
            register(Components::BibData::BibliographicItem,
                     BibliographyEntry.new(**))
          end
        end
      end
    end
  end
end
