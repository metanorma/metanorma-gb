# frozen_string_literal: true

module Metanorma
  module Gb
    module Docx
      module Model
        # Keep the section types the adapter's renderers dispatch on.
        module Sections
          Preface = Metanorma::Iso::Document::Sections::IsoPreface
          Body = Metanorma::Iso::Document::Sections::IsoSections
          Annex = Metanorma::Iso::Document::Sections::IsoAnnexSection
          Bibliography = Metanorma::Standoc::Document::Sections::BibliographySection
        end
      end
    end
  end
end
