# frozen_string_literal: true

require "metanorma/iso/html"

module Metanorma
  module Gb
    # HTML format slice for the flavor: the renderer, registered with
    # the harness from gb/document.rb. Renders iso-style; the GB root
    # uses the ISO section classes, which the ISO renderer registers.
    module Html
      autoload :Renderer, "#{__dir__}/html/renderer"

      # The flavor's theme directory: theme.yaml under themes/gb/.
      THEMES_DIR = File.expand_path("themes", __dir__).freeze
      THEME_DIR = File.join(THEMES_DIR, "gb").freeze

      # The GB flavor owns its presentation theme: register it so
      # metanorma-document resolves Theme.load(:gb) to this gem's copy
      # (metanorma-document#219: the engine carries no brand themes).
      Metanorma::Html::Theme.register_themes_dir(THEMES_DIR)
    end
  end
end
