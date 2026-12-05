# frozen_string_literal: true

require_relative "gb_elements"

module Metanorma
  module Gb
    # The GB flavour's citation renderer: the relaton-render General
    # facade over this gem's GB/T 7714—2015 CitationStyle instances,
    # one per document language.
    class CitationStyle < ::Relaton::Render::General
      STYLES = {
        "zh" => File.join(__dir__, "gb-style-zh.yml"),
        "en" => File.join(__dir__, "gb-style-en.yml"),
      }.freeze

      def style_path(lang)
        STYLES[lang.to_s] || STYLES["en"]
      end

      def initialize(options = {})
        super
        options = deep_symbolize(options)
        @renderer_opts[:style] = options[:style] || style_path(@lang)
        @renderer = renderer_with_elements(**@renderer_opts)
      end

      # A collection's items may each declare their own language: the
      # per-language renderer carries the GB elements and style too
      def renderer_for(lang)
        return @renderer if lang.nil? || lang == @lang

        @renderers_by_lang[lang] ||= renderer_with_elements(
          **@renderer_opts,
          lang: lang,
          script: %w(ja ko zh).include?(lang) ? nil : "Latn",
        )
      end

      private

      def renderer_with_elements(**)
        ::Relaton::Render::Iso690::Renderer.new(
          **, elements: GbElements::ELEMENTS,
        )
      end
    end
  end
end
