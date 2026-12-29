# frozen_string_literal: true

require_relative "gb_elements"

module Metanorma
  module Gb
    # The GB flavour's citation renderer: the relaton-render General
    # facade over this gem's GB/T 7714—2015 CitationStyle instances,
    # one per document language.
    class CitationStyle < ::Relaton::Render::General
      STYLES = {
        "zh" => File.join(__dir__, "gb-style-zh.yml").freeze,
        "en" => File.join(__dir__, "gb-style-en.yml").freeze,
      }.freeze

      # GB/T 7714—2015 separates citation fields with the half-width forms
      # the standard prints. The caller's i18n hash carries the document
      # body's punctuation (GB/T 15834's fullwidth comma), which is not the
      # citation convention, so the citation layer pins its own.
      CITATION_PUNCT = {
        "comma" => ",",
        "separator-space" => " ",
      }.freeze

      def style_path(lang)
        STYLES[lang.to_s] || STYLES["en"]
      end

      def initialize(options = {})
        super(**with_citation_punct_options(options))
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

      # Options for the facade with the citation punctuation pinned in the
      # i18n hash: the caller's punct subtree carries through the renderer
      # (relaton#597), so the citation layer states its own separator bytes
      # after it
      def with_citation_punct_options(options)
        options = options.dup
        hash = options[:i18nhash].is_a?(Hash) ? options[:i18nhash].dup : {}
        punct = (hash["punct"] || hash[:punct] || {}).dup
        hash.delete("punct")
        hash.delete(:punct)
        hash["punct"] = punct.merge(CITATION_PUNCT)
        options.merge(i18nhash: hash)
      end

      def renderer_with_elements(**)
        ::Relaton::Render::Iso690::Renderer.new(
          **, elements: GbElements::ELEMENTS,
        )
      end
    end
  end
end
