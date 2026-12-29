# frozen_string_literal: true

require "metanorma/iso/document"
require "uniword"
require "isodoc/iso/docx"
require_relative "../numbering"
require_relative "../../i18n"

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # Standalone block renderer; the walker supplies a stable clause or
        # figure/table scope, including when returning from a nested clause.
        class BlocksRenderer
          include IsoDoc::Iso::Docx::Renderers::Base
          include IsoDoc::Iso::Docx::Renderers::NoteContent

          def initialize(document:, template: "national",
                         english_paragraphs: {}, **)
            super(**)
            @english_paragraphs = english_paragraphs || {}
            @numbering = document.model.numbering_configuration
            @numbering_resolver = Numbering.new(template: template)
            load_styles(template)
            @instances = {}
          end

          def load_styles(template)
            inventory = YAML.safe_load_file(
              File.join(Numbering::DATA_DIR, "style_inventory.yml"),
            ).fetch("templates").find { |entry| entry.fetch("key") == template }
            @styles = inventory.fetch("styles").to_h do |style|
              [style.fetch("name"), style]
            end
            @constructs = YAML.safe_load_file(
              File.join(Numbering::DATA_DIR, "style_mapping.yml"),
            ).fetch("constructs")
          end
          private :load_styles

          def render_note(note, doc, clause:, numbered: true)
            @context.with_note do
              primary = Array(note.fmt_name).first
              label = collect_all_text(primary).strip
              positions = @english_paragraphs.fetch(note.id, [])
              properties = note_properties(label, clause, numbered, positions)
              leads = translations_for(note, positions, label, numbered)
              render_block(note, doc, properties, leads)
            end
          end

          def render_example(example, doc, clause:, numbered: true)
            @context.with_example do
              properties = block_properties("example", clause, numbered)
              render_block(example, doc, properties)
            end
          end

          # scope identifies the owning figure or table, not an individual fn.
          def render_footnote(footnote, doc, scope:)
            properties = block_properties("figure-table-footnote", scope, true)
            render_block(footnote, doc, properties)
          end

          private

          def note_properties(label, clause, numbered, positions)
            if positions.empty? && label.match?(/\A(?:英文注|NOTE\b)/i)
              english_note_properties(label, numbered)
            else
              block_properties("note", clause, numbered)
            end
          end

          def translations_for(note, positions, label, numbered)
            return {} if positions.empty?

            # With no Chinese paragraph to carry Word's number, the first
            # English paragraph is the note body rather than a translation.
            english = english_note_properties(label, numbered)
            leads = positions.to_h { |index| [index, english] }
            leads.delete(0) if numbered && all_english?(note, positions)
            leads
          end

          def all_english?(note, positions)
            children = body_children(note)
            return false unless plain_paragraph?(children.first)

            children.count { |child| plain_paragraph?(child) } == positions.size
          end

          def english_note_properties(label, numbered)
            key = numbered ? "note[numbered]" : "note"
            name = @constructs.key("#{key}[@language=en]")
            style = @styles.fetch(name)
            { style_id: style.fetch("id"), num_id: 0, ilvl: 0,
              label: english_note_label(label),
              continuation: continuation_style("note", numbered) }
          end

          def english_note_label(label)
            @english ||= IsoDoc::Gb::I18n.new("en", "Latn").get
            title = [@english.fetch("note"), label[/\d+/]].compact.join(" ")
            title + @english.fetch("note_delimiter")
          end

          def block_properties(family, scope, numbered)
            resolved = if numbered
                         @numbering_resolver.resolve(family)
                       else
                         unnumbered_properties(family)
                       end
            key = [family, scope, numbered]
            instance = @instances[key] ||= restart_instance(resolved)
            resolved.merge(num_id: instance.num_id,
                           continuation: continuation_style(family, numbered))
          end

          def unnumbered_properties(family)
            name = family == "note" ? "标准文件_注：" : "标准文件_示例："
            style = @styles.fetch(name)
            { style_id: style.fetch("id"), num_id: style.fetch("num_id"),
              ilvl: style.fetch("ilvl", "0") }
          end

          def continuation_style(family, numbered)
            name = case family
                   when "example" then "标准文件_示例后续"
                   when "note" then numbered ? "注×:后续" : "注:后续"
                   else "图表脚注说明"
                   end
            @styles.fetch(name).fetch("id")
          end

          def restart_instance(resolved)
            source = source_instance(resolved.fetch(:num_id))
            ilvl = resolved.fetch(:ilvl).to_i
            instance = @numbering.add_instance(
              abstract_num_id: source.abstract_num_id,
            )
            instance.lvl_overrides = source.lvl_overrides.reject do |entry|
              entry.ilvl == ilvl
            end
            instance.lvl_overrides << start_override(source, ilvl)
            instance
          end

          def source_instance(num_id)
            @numbering.get_instance(num_id.to_i) ||
              raise(ArgumentError, "Missing SET 2025 template numId #{num_id}")
          end

          def start_override(source, ilvl)
            definition = @numbering.get_definition(source.abstract_num_id)
            level = definition.levels.find { |entry| entry.ilvl == ilvl }
            model = Uniword::Wordprocessingml
            model::LevelOverride.new(
              ilvl: ilvl,
              startOverride: model::StartOverride.new(val: level.start_value),
            )
          end

          def render_block(node, doc, properties, leads = {})
            children = body_children(node)
            lead = children.shift if plain_paragraph?(children.first)
            para = block_lead(lead, leads, properties)
            anchor_paragraph(node, para)
            append_paragraph(lead, doc, para)
            offset = lead ? 1 : 0
            render_children(children, doc, properties, leads, offset)
          end

          # An empty lead before a list already carries the Chinese number.
          # Only an English opening paragraph defers it to the Chinese text.
          def block_lead(lead, leads, properties)
            return lead_paragraph(properties) unless lead && leads[0]

            index = 1
            index += 1 while leads.key?(index)
            leads[index] = properties
            lead_paragraph(leads[0])
          end

          def lead_paragraph(properties)
            para = build_paragraph(properties.fetch(:style_id))
            para.numbering(properties.fetch(:num_id), properties.fetch(:ilvl))
            para << properties[:label] if properties[:label]
            para
          end

          def body_children(node)
            block_children(node).reject do |child|
              child.equal?(attribute_value(node, :fmt_fn_label))
            end
          end

          def render_children(children, doc, properties, leads, index)
            children.each do |child|
              next @walker.dispatch(child, doc) unless plain_paragraph?(child)

              para = child_paragraph(properties, leads[index])
              append_paragraph(child, doc, para)
              index += 1
            end
          end

          def child_paragraph(properties, lead)
            return lead_paragraph(lead) if lead

            para = build_paragraph(properties.fetch(:continuation))
            para.numbering(0)
            para
          end

          def append_paragraph(node, doc, para)
            if node
              anchor_paragraph(node, para)
              @inline_renderer.render(node, para)
            end
            doc << para
          end
        end
      end
    end
  end
end
