# frozen_string_literal: true

require "bundler/setup"
require "metanorma/document"
require_relative "../../../lib/metanorma-gb"
require_relative "../../../lib/metanorma/gb"
require_relative "../../../lib/metanorma/gb/html"

RSpec.describe Metanorma::Gb::Html::Renderer do
  let(:themes_dir) do
    File.expand_path("../../../lib/metanorma/gb/themes", __dir__)
  end
  let(:theme_dir) { Metanorma::Gb::Html::THEME_DIR }
  let(:engine_dir) do
    File.join(Metanorma::Html::Theme::THEMES_DIR, "gb")
  end

  it "points THEME_DIR at this gem's themes/gb copy" do
    expect(theme_dir).to eq(File.join(themes_dir, "gb"))
  end

  it "carries the theme.yaml of the theme dir" do
    expect(File.file?(File.join(theme_dir, "theme.yaml"))).to be(true)
  end

  it "loads via the harness's theme-dir override path" do
    theme = Metanorma::Html::Theme.from_theme_dir(theme_dir)
    expect(theme.theme_dir).to eq(theme_dir)
  end

  it "defaults the renderer to the flavor theme dir" do
    expect(described_class.new.resolve_theme.theme_dir).to eq(theme_dir)
  end

  it "defaults the renderer away from the engine's data/themes copy" do
    expect(described_class.new.resolve_theme.theme_dir).not_to eq(engine_dir)
  end

  it "resolves Theme.load(:gb) to the gem's registered copy" do
    expect(Metanorma::Html::Theme.load(:gb).theme_dir).to eq(theme_dir)
  end

  it "does not inherit the theme dir into subclasses" do
    derived = Class.new(described_class)
    expect(derived.theme_dir).to be_nil
  end
end
