# frozen_string_literal: true

require "bundler"

RSpec.describe "Dependency floors" do # rubocop:disable RSpec/DescribeClass
  def allowed?(dependencies, name, version)
    dependencies.find { |dependency| dependency.name == name }
      .requirement.satisfied_by?(Gem::Version.new(version))
  end

  let(:gemspec) do
    Bundler.load_gemspec(File.expand_path("../metanorma-gb.gemspec", __dir__))
  end

  # Installs of the gem read the gemspec only, not the Gemfile.
  it "keeps plugins that clash with lutaml out of the gemspec",
     :aggregate_failures do
    dependencies = gemspec.dependencies
    expect(allowed?(dependencies, "metanorma-plugin-lutaml", "0.7.120"))
      .to be(false)
    expect(allowed?(dependencies, "metanorma-plugin-lutaml", "0.7.121"))
      .to be(true)
  end

  it "takes nokogiri 1.19 or a later 1.x in the Gemfile",
     :aggregate_failures do
    dependencies = Bundler.definition.dependencies
    expect(allowed?(dependencies, "nokogiri", "1.18.10")).to be(false)
    expect(allowed?(dependencies, "nokogiri", "1.19.0")).to be(true)
    expect(allowed?(dependencies, "nokogiri", "2.0.0")).to be(false)
  end
end
