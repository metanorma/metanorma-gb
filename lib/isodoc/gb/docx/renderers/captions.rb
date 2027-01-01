# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # Keep the bookmark on the first caption in presentation order.
        module Captions
          private

          def render_captions(block, doc, key)
            source = @multilingual_captions[block.id]
            entries = captions(source || block)
            languages = caption_languages(source, entries)
            unnumbered = attribute_value(block, :unnumbered)
            entries.each_with_index do |(name, formatted), index|
              style = caption_style(key, languages, index)
              para = build_paragraph(style)
              para.numbering(0) if formatted || unnumbered
              append_caption(block, name, para, index, doc)
            end
          end

          # Caption models before metanorma 3.6.21 have no language reader.
          def caption_languages(source, entries)
            return source.languages if source

            entries.map { |name, _| attribute_value(name, :language) }
          end

          def captions(source)
            names = Array(source.name)
            formatted = Array(source.fmt_name)
            Array.new([names.size, formatted.size].max) do |index|
              [formatted[index] || names[index], !formatted[index].nil?]
            end
          end

          def caption_style(key, languages, index)
            # Older presentation XML supplies untagged Chinese-first names.
            language = languages[index]
            language = "en" if index == 1 && languages.compact.empty?
            return construct_style("#{key}[@language=en]") if language == "en"

            construct_style(@context.in_annex ? "annex/#{key}" : key)
          end

          def append_caption(block, name, para, index, doc)
            if index.zero?
              with_bookmark(block, para) { @inline_renderer.render(name, para) }
            else
              @inline_renderer.render(name, para)
            end
            doc << para
          end
        end
      end
    end
  end
end
