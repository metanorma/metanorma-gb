# frozen_string_literal: true

module IsoDoc
  module Gb
    module Docx
      module Renderers
        # Keep the bookmark on the first caption in presentation order.
        module Captions
          private

          def render_captions(block, doc, key)
            languages = @caption_languages[attribute_value(block, :id)] || []
            unnumbered = attribute_value(block, :unnumbered)
            captions(block).each_with_index do |(name, formatted), index|
              style = caption_style(key, languages, index)
              para = build_paragraph(style)
              para.numbering(0) if formatted || unnumbered
              append_caption(block, name, para, index, doc)
            end
          end

          def captions(block)
            names = Array(block.name)
            formatted = formatted_captions(block)
            Array.new([names.size, formatted.size].max) do |index|
              [formatted[index] || names[index], !formatted[index].nil?]
            end
          end

          # The model holds one fmt-name per block. The adapter passes all of
          # them for the blocks that have one per language.
          def formatted_captions(block)
            @formatted_captions[attribute_value(block, :id)] ||
              Array(block.fmt_name)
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
