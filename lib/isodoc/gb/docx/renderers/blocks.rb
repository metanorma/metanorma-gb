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
        # The TCS styles supply a label unless presentation XML already
        # carries one. ISO keeps that label with the first body paragraph.
        module BlockLabel
          private

          def with_inline_label(node, doc, key)
            key = :note if key == :note_indent
            if !attribute_value(node, :autonum).to_s.strip.empty? ||
                label_number?(node.fmt_name)
              key = :"#{key}_numbered"
            end
            super
          end

          # The number can sit directly in fmt-name or in a caption span.
          # A semx for the author's title can contain digits of its own.
          def label_number?(label)
            number = attribute_collection(label, :semx).any? do |part|
              part.element_attr == "autonum" &&
                !collect_all_text(part).strip.empty?
            end
            number || attribute_collection(label, :span).any? do |span|
              label_number?(span)
            end
          end

          def append_label(para, text, **)
            if text
              para.numbering(0)
              para.indent(**@resolver.label_indent(para.style.value))
            end
            super
          end
        end

        class Note < IsoDoc::Iso::Docx::Renderers::NoteRenderer
          include BlockLabel
        end

        class Example < IsoDoc::Iso::Docx::Renderers::ExampleRenderer
          include BlockLabel

          private

          # Cell examples can contain text directly, without a wrapping p.
          # Give it the same label and style as an explicit paragraph.
          def block_children(node)
            body = node.class.attributes.keys - LABEL_ATTRS
            children = each_ordered_element(node, allow_filter: body)
            children.filter_map do |type, child|
              next child if type == :element

              PLAIN_PARAGRAPH_CLASS.new(text: [child]) unless child.strip.empty?
            end
          end
        end

        module AnchorFirst
          def render(node, doc)
            IsoDoc::Iso::Docx::Renderers::Anchoring.anchor_first(
              @context, node, doc
            ) { super }
          end
        end

        class Quote < IsoDoc::Iso::Docx::Renderers::QuoteRenderer
          prepend AnchorFirst

          private

          # ISO omits examples from the quote body. Merge them in XML order
          # while keeping ISO's distinction between paragraphs and notes.
          def body_blocks(quote)
            blocks = super
            examples = attribute_collection(quote, :example)
            return blocks if examples.empty?

            examples.each { |example| blocks << [:example, example] }
            return blocks unless ordered?(quote)

            by_node = {}.compare_by_identity
            blocks.each { |pair| by_node[pair.last] = pair }
            each_ordered_element(quote).filter_map { |_, node| by_node[node] }
          end
        end

        # GB supplies the warning and its delimiter in fmt-name. Keep it
        # with the lead paragraph, without ISO's box or a TCS note number.
        class Admonition < IsoDoc::Iso::Docx::Renderers::AdmonitionRenderer
          prepend AnchorFirst

          BODY = %i[paragraphs ul ol dl quote figure note example].freeze

          def render(node, doc)
            children = block_children(node)
            return render_inline_body(node, doc) if children.empty?

            title = node.fmt_name || attribute_value(node, :name)
            doc << labelled_paragraph(title, children) if title
            children.each { |child| @walker.dispatch(child, doc) }
          end

          private

          def block_children(node)
            each_ordered_element(node, allow_filter: BODY)
              .filter_map { |type, child| child if type == :element }
          end

          def labelled_paragraph(title, children)
            para = build_paragraph(:admonition)
            @inline_renderer.render(title, para)
            return para.keep_next unless inline_label_paragraph?(children)

            lead = children.shift
            para << " " unless para.model.text.end_with?(" ")
            anchor_paragraph(lead, para)
            @inline_renderer.render(lead, para)
            para
          end
        end

        class References < IsoDoc::Iso::Docx::Renderers::ReferencesRenderer
          def initialize(**)
            super
            @clause = Clause.new(**)
          end

          def render(section, doc)
            # ISO enters the bibliography context for every references section.
            # Check its parent first to distinguish a group from a body section.
            @grouped = @context.in_bibliography &&
              @context.section_depth.positive?
            super
          end

          private

          def render_heading(section, doc)
            if @context.in_normative
              return @clause.render_section_title(section, doc)
            end

            title = section.fmt_title || section.title
            return unless title

            para = bibliography_heading
            with_bookmark(section, para) do
              @inline_renderer.render_heading(title, para)
            end
            doc << para
          end

          def bibliography_heading
            return build_paragraph(:bibliography_title) unless @grouped

            style = @resolver.heading_style(@context.section_depth)
            para = build_paragraph(style)
            para.numbering(0)
            para
          end
        end

        class BibliographyEntry < IsoDoc::Iso::Docx::Renderers::BibliographyRenderer
          def render(bibitem, doc)
            return if bibitem.hidden

            super
          end

          private

          def bib_item_style
            @resolver.paragraph_style(:bibliography_entry)
          end

          # TCS gives 参考文献 the same pagination and outline as its title.
          # Explicit off values override the style even when Word inherits it.
          def render_bib_entry_content(bibitem, para)
            props = para.model.properties
            props.keep_next_wrapper =
              Uniword::Properties::KeepNext.new(val: false)
            props.page_break_before_wrapper =
              Uniword::Properties::PageBreakBefore.new(val: false)
            para.outline_level = Uniword::Properties::OutlineLevel.new(value: 9)
            para.align = "both"
            para.spacing(before: 0, after: 0)
            super
          end
        end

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

            # A numbered English-only body must advance the Word sequence.
            return {} if numbered && all_english?(note, positions)

            { positions.first => english_note_properties(label, numbered) }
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
            first = leads[0] if lead
            para = lead_paragraph(first || properties)
            defer_primary_lead(node, leads, properties) if first
            anchor_paragraph(node, para)
            append_paragraph(lead, doc, para)
            offset = lead ? 1 : 0
            render_children(children, doc, properties, leads, offset)
          end

          # Skip all opening English paragraphs, including continuations.
          def defer_primary_lead(note, leads, properties)
            positions = @english_paragraphs.fetch(note.id)
            index = 1
            index += 1 while positions.include?(index)
            leads[index] = properties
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
