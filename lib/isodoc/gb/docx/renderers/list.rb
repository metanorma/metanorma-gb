# frozen_string_literal: true

require "metanorma/iso/document"
require "uniword"
require "isodoc/iso/docx"
require_relative "../numbering"

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # Keep presentation labels for markers or levels without a matching
        # SET 2025 numbering definition (for example, uppercase letters).
        class OrderedListRenderer < IsoDoc::Iso::Docx::Renderers::OrderedListRenderer
          def initialize(template:, **options)
            super(**options)
            @options = options.merge(template: template)
          end

          def render(list, doc)
            return super unless template_numbering?(list.type || "arabic")

            @native ||= ListRenderer.new(document: doc, **@options)
            @native.render(list, doc)
          end

          private

          def template_numbering?(type)
            return ListRenderer::FAMILIES.key?(type) if list_level.zero?

            type == "arabic" && list_level <= 2
          end

          def render_item(item, doc, style, num_id)
            style ||= @resolver.paragraph_style!(:list_paragraph)
            super
          end
        end

        # Unordered lists use the SET 2025 一级项/二级项/三级项 numberings by
        # nesting depth; deeper levels fall back to the ISO rendering.
        class UnorderedListRenderer < IsoDoc::Iso::Docx::Renderers::UnorderedListRenderer
          def initialize(template:, **options)
            super(**options)
            @options = options.merge(template: template)
          end

          def render(list, doc)
            return super if list_level >= 3

            @native ||= ListRenderer.new(document: doc, **@options)
            @native.render(list, doc)
          end
        end

        # Use the SET 2025 numbering definitions in the loaded Word template.
        class ListRenderer # rubocop:disable Naming/FileName
          include IsoDoc::Iso::Docx::Renderers::Base
          include IsoDoc::Iso::Docx::Renderers::ListAttachments
          include IsoDoc::Iso::Docx::Renderers::ListItemContent

          FAMILIES = {
            "arabic" => "decimal", "alphabet" => "alpha",
            "roman" => "roman-lower", "roman_upper" => "roman-upper",
            "boxed" => "boxed"
          }.freeze
          RESTARTED = FAMILIES.values.freeze

          def initialize(document:, template: "national", **)
            super(**)
            @numbering_resolver = Numbering.new(template: template)
            @numbering = document.model.numbering_configuration
            @styles = document.model.styles_configuration
          end

          # The source walker can pass a marker type for unordered lists,
          # since the shared UnorderedList model has no type attribute.
          def render(list, doc, type: nil)
            previous = @list_properties
            @list_properties = list_properties(list, type)
            Array(list.listitem).each { |item| render_item(item, doc) }
            render_attached_notes(list, doc)
          ensure
            @list_properties = previous
          end

          private

          def render_item(item, doc)
            para = build_paragraph(@list_properties.fetch(:style_id))
            para.numbering(@list_properties.fetch(:num_id),
                           @list_properties.fetch(:ilvl))
            render_item_content(item, doc, para)
          end

          def list_properties(list, type)
            family = list_family(list, type)
            resolved = @numbering_resolver.resolve(family, level: list_level)
            ilvl = resolved.fetch(:ilvl).to_i
            source = source_instance(resolved.fetch(:num_id))
            level = numbering_level(source, ilvl)
            indent = text_indent(level, resolved.fetch(:style_id))
            resolved.merge(num_id: item_num_id(family, source, list, level),
                           ilvl: ilvl, indent: indent)
          end

          # Markers that do not count need no restart: keep the template's
          # own numId.
          def item_num_id(family, source, list, level)
            return source.num_id unless RESTARTED.include?(family)

            new_instance(source, list, level).num_id
          end

          def list_family(list, type)
            default = list.respond_to?(:type) ? list.type || "arabic" : "dash"
            marker = (type || default).to_s
            family = FAMILIES.fetch(marker, marker)
            # The template places nested decimal markers in the alphabet list.
            family == "decimal" && list_level.positive? ? "alpha" : family
          end

          def source_instance(num_id)
            @numbering.get_instance(num_id.to_i) ||
              raise(ArgumentError, "Missing SET 2025 template numId #{num_id}")
          end

          def numbering_level(source, ilvl)
            definition = @numbering.get_definition(source.abstract_num_id)
            definition.levels.find { |entry| entry.ilvl == ilvl } ||
              raise(ArgumentError, "Missing SET 2025 template ilvl #{ilvl}")
          end

          def text_indent(level, style_id)
            style = @styles.style_by_id(style_id)
            left_indent(level.pPr) || left_indent(style&.pPr) ||
              raise(ArgumentError,
                    "No SET 2025 text indent for #{style_id} " \
                    "at ilvl #{level.ilvl}")
          end

          def left_indent(properties)
            properties&.indentation&.left
          end

          def new_instance(source, list, level)
            instance = @numbering.add_instance(
              abstract_num_id: source.abstract_num_id,
            )
            instance.lvl_overrides = source.lvl_overrides.dup
            start = list.start if list.respond_to?(:start)
            apply_start(instance, level, start)
            instance
          end

          def apply_start(instance, level, start)
            overrides = instance.lvl_overrides
            existing = overrides.find { |override| override.ilvl == level.ilvl }
            return if start.nil? && existing&.startOverride

            # Word needs an explicit restart even when the start is unchanged.
            overrides.delete(existing)
            overrides << start_override(level.ilvl, start || level.start_value)
          end

          def start_override(ilvl, start)
            model = Uniword::Wordprocessingml
            model::LevelOverride.new(
              ilvl: ilvl, startOverride: model::StartOverride.new(val: start),
            )
          end

          def render_item_blocks(item, doc, lead)
            skipped = [lead, *item.fmt_name]
            @context.with_list do
              each_ordered_element(item) do |type, child|
                next if type == :text ||
                  skipped.any? { |node| child.equal?(node) }

                render_follow_on(child, doc)
              end
            end
          end

          def render_follow_on(child, doc)
            paragraph =
              Metanorma::Document::Components::Paragraphs::ParagraphBlock
            return @walker.dispatch(child, doc) unless child.is_a?(paragraph)

            para = build_paragraph(@list_properties.fetch(:style_id))
            para.numbering(0)
            para.indent(left: @list_properties.fetch(:indent), hanging: 0)
            anchor_paragraph(child, para)
            render_continuation(child, doc, para)
          end

          def render_continuation(paragraph, doc, para)
            if embedded_item_block?(paragraph)
              paragraph_renderer
                .render_with_leading_paragraph(paragraph, doc, para)
            else
              @inline_renderer.render(paragraph, para)
              doc << para
            end
          end

          def paragraph_renderer
            IsoDoc::Iso::Docx::Renderers::ParagraphRenderer.new(
              resolver: @resolver, context: @context,
              inline_renderer: @inline_renderer, walker: @walker
            )
          end
        end
      end
    end
  end
end
