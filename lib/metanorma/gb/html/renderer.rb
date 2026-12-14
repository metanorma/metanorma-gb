# frozen_string_literal: true

require "metanorma/gb/cover/fields"

module Metanorma
  module Gb
    module Html
      # GB documents render iso-style; the GB root uses the ISO
      # section classes the parent renderer already registers — only
      # the root itself needs dispatch (exact-class, OGC pattern).
      class Renderer < Metanorma::Iso::Html::Renderer
        # --- Flavor theme wiring ---

        # Per-class flavor theme dir (the iso#1929 convention): this
        # subclass declares its own gem's dir — subclasses do not
        # inherit ISO's.
        @theme_dir = THEME_DIR

        class << self
          attr_accessor :theme_dir
        end

        # The flavor's own theme dir, loaded through the same
        # Theme.from_theme_dir path the harness's theme_override seam
        # uses (BaseRenderer#load_theme_override): GB rendering reads
        # this gem's theme.yaml directly and never falls back to the
        # engine's data/themes copies. An explicit `theme:` passed to
        # Generator.generate still wins.
        def resolve_theme
          return load_theme_override(@theme_override) if @theme_override

          if (dir = self.class.theme_dir)
            Metanorma::Html::Theme.from_theme_dir(dir)
          else
            Metanorma::Html::Theme.load(flavor_name)
          end
        end

        register_render "Metanorma::Gb::Document::Root", :render_document

        # --- Cover page ---

        # The cover follows the SAC standard templates (SET 2025): the
        # ICS and CCS numbers, the class of standard, the document
        # number, the replaced documents, the title in Chinese with its
        # English equivalent, the relation to an international standard,
        # the draft category and completion date of a draft, the issue
        # and implementation dates, and the issuing body.
        # The front-matter slot renders the theme's cover template with
        # the generic assigns; the GB cover vocabulary rides on top.
        def front_matter_assigns(doc)
          bibdata = doc.bibdata
          super.merge(bibdata ? cover_assigns(bibdata) : {})
        end

        def render_coverpage(doc)
          bibdata = doc.bibdata
          return "" unless bibdata

          render_liquid("cover.html.liquid", cover_assigns(bibdata))
        end

        def cover_assigns(bibdata)
          Cover::Fields.new(bibdata).to_h
        end
      end
    end
  end
end
