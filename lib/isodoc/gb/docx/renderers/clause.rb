# frozen_string_literal: true

require "isodoc/iso/docx"
require_relative "../numbering"
require_relative "../../set2025"

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # Reuse ISO's inline traversal with an explicit numbering decision
        # for heading styles that belong to the GB templates.
        class HeadingInlineRenderer < IsoDoc::Iso::Docx::InlineRenderer
          def with_untitled_numbering(numbering)
            previous = @untitled_numbering
            @untitled_numbering = numbering
            yield
          ensure
            @untitled_numbering = previous
          end

          def emit_clause_number(paragraph, number, names)
            if (numbering = @untitled_numbering)
              @untitled_numbering = nil
              paragraph.style = numbering.fetch(:style_id)
              paragraph.numbering(numbering.fetch(:num_id),
                                  numbering.fetch(:ilvl))
              number = nil
            end
            super
          end

          def render_heading_without_number(title, paragraph)
            previous = @strip_heading_number
            @strip_heading_number = true
            render_heading(title, paragraph)
          ensure
            @strip_heading_number = previous
          end

          private

          def strip_autonum_for?(paragraph)
            @strip_heading_number || super
          end
        end

        module TemplateHeadings
          def initialize(template: Set2025.template_for, **)
            super(**)
            @heading_numbering = Numbering.new(template: template.key)
            @heading_constructs = heading_data("style_mapping")
              .fetch("constructs")
            index_heading_styles(paragraph_styles(template.key))
          end

          private

          def index_heading_styles(styles)
            @heading_styles = styles.to_h do |entry|
              [entry.fetch("name"), entry]
            end
            @heading_styles_by_id = styles.to_h do |entry|
              [entry.fetch("id"), entry]
            end
          end

          def paragraph_styles(template_key)
            inventory = heading_data("style_inventory").fetch("templates")
              .find { |entry| entry.fetch("key") == template_key }
            inventory.fetch("styles").select do |style|
              style.fetch("type") == "paragraph"
            end
          end

          def heading_data(name)
            YAML.safe_load_file(File.join(Numbering::DATA_DIR, "#{name}.yml"))
          end

          def heading_style(construct)
            name = @heading_constructs.find do |_, keys|
              Array(keys).include?(construct)
            end&.first
            @heading_styles[name]
          end

          def numbered_style?(style)
            while style
              return style["num_id"] != "0" if style.key?("num_id")

              style = @heading_styles_by_id[style["based_on"]]
            end
            false
          end

          def heading_paragraph(style_id, numbering = nil)
            paragraph = build_unstyled_paragraph
            paragraph.style = style_id if style_id
            if numbering
              paragraph.numbering(numbering.fetch(:num_id),
                                  numbering.fetch(:ilvl))
            end
            paragraph
          end

          def append_heading(section, doc, paragraph, &)
            with_bookmark(section, paragraph, &)
            doc << paragraph
          end
        end

        class ClauseRenderer < IsoDoc::Iso::Docx::Renderers::ClauseRenderer
          include TemplateHeadings

          def initialize(share_chapter_counter: false, **)
            super(**)
            @share_chapter_counter = share_chapter_counter
          end

          private

          def render_untitled_section(section, doc)
            return super unless numbered_untitled_clause?(section)

            inline = starts_with_paragraph?(section)
            return super if !inline && section_title(section)

            names = untitled_bookmark_names(section)
            @inline_renderer.with_untitled_numbering(untitled_numbering) do
              render_untitled_body(section, doc, names, inline)
            end
          end

          # Word tracks each numId independently. In a complete document the
          # untitled styles must continue the preceding titled chapter's list.
          def untitled_numbering
            depth = @context.section_depth
            if depth == 1
              style = heading_style("clause[titleless]")
              return @heading_numbering.resolve("chapter")
                  .merge(style_id: style.fetch("id"))
            end

            numbering = @heading_numbering.resolve("untitled-#{depth - 2}")
            return numbering unless @share_chapter_counter

            chapter = @heading_numbering.resolve("chapter")
            numbering.merge(num_id: chapter.fetch(:num_id))
          end

          def starts_with_paragraph?(section)
            first = section.paragraphs.first
            return false unless first
            return true unless ordered?(section)

            label = Metanorma::Document::Components::Inline::FmtXrefLabelElement
            each_ordered_element(section) do |type, child|
              next unless type == :element
              next if child.equal?(section_title(section)) || child.is_a?(label)

              return child.equal?(first)
            end
            false
          end

          def render_untitled_body(section, doc, names, inline)
            if inline
              @inline_renderer.with_clause_number(nil, names) do
                walk_children(section, doc)
              end
            else
              render_number_paragraph(nil, names, doc)
              walk_children(section, doc)
            end
          end

          def numbered_untitled_clause?(section)
            (1..6).cover?(@context.section_depth) &&
              !@context.in_introduction && !@context.in_annex &&
              !section.unnumbered && !@context.suppress_heading_numbers?
          end

          def render_section_title(section, doc)
            style, numbering = clause_heading
            paragraph = heading_paragraph(style&.fetch("id"), numbering)
            numbered = numbering || numbered_style?(style)
            if numbered && @context.suppress_heading_numbers?
              paragraph.numbering(0)
            end
            append_heading(section, doc, paragraph) do
              render_clause_text(section_title(section), paragraph, numbered)
            end
          end

          def render_clause_text(title, paragraph, numbered)
            if numbered
              @inline_renderer.render_heading_without_number(title, paragraph)
            else
              @inline_renderer.render(title, paragraph)
            end
          end

          def clause_heading
            depth = @context.section_depth
            if @context.in_introduction
              [heading_style("introduction/clause/title[#{depth}]"), nil]
            elsif @context.in_annex
              [heading_style("annex/clause/title[#{depth}]"), nil]
            else
              style = heading_style("clause/title[#{depth}]")
              family = depth == 1 ? "chapter" : "clause-#{depth - 1}"
              [style, (@heading_numbering.resolve(family) if style)]
            end
          end
        end

        class PrefaceRenderer < IsoDoc::Iso::Docx::PrefaceRenderer
          include TemplateHeadings

          private

          def render_titled_section(section, doc, style_key)
            return super unless style_key == :introduction

            render_introduction_title(section, doc)
            @walker.walk(section, doc)
          end

          def render_introduction_title(section, doc)
            title = section.fmt_title || section.title
            return unless title

            numbering = @heading_numbering.resolve("intro")
            paragraph = heading_paragraph(numbering.fetch(:style_id), numbering)
            append_heading(section, doc, paragraph) do
              @inline_renderer.render_heading_without_number(title, paragraph)
            end
          end
        end

        class AnnexRenderer < IsoDoc::Iso::Docx::Renderers::AnnexRenderer
          include TemplateHeadings

          OBLIGATIONS = {
            "normative" => "（规范性）",
            "informative" => "（资料性）",
          }.freeze

          def initialize(language: "zh", **)
            super(**)
            @english_label = language.to_s == "en"
          end

          private

          def untitled?(_section)
            false # Even a titleless annex needs its numbered label.
          end

          def render_section_title(section, doc)
            render_label(section, doc)
            render_obligation(section, doc)
            title = annex_title(section)
            return if !title || heading_body_empty?(title)

            paragraph = annex_paragraph("annex/title")
            @inline_renderer.render(title, paragraph)
            doc << paragraph
          end

          def render_obligation(section, doc)
            obligation = OBLIGATIONS[section.obligation]
            return unless obligation

            paragraph = annex_paragraph("annex/title/normativity")
            paragraph << obligation
            doc << paragraph
          end

          def annex_title(section)
            formatted = section.fmt_title&.semx&.find do |part|
              part.element_attr == "title"
            end
            formatted || section.title
          end

          def render_label(section, doc)
            construct, family = if @english_label
                                  ["annex/title/label[@language=en]",
                                   "annex-en"]
                                else
                                  ["annex/title/label", "annex"]
                                end
            paragraph = annex_paragraph(construct,
                                        @heading_numbering.resolve(family))
            append_heading(section, doc, paragraph) { nil }
          end

          def annex_paragraph(construct, numbering = nil)
            heading_paragraph(heading_style(construct)&.fetch("id"), numbering)
          end
        end
      end
    end
  end
end
