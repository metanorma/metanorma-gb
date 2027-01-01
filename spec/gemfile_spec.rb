# frozen_string_literal: true

# Loads only Bundler: a bundle that cannot load metanorma would stop
# spec_helper before these checks could report the cause.
require "bundler"

# rubocop:disable-next RSpec/DescribeClass
RSpec.describe "Gemfile" do
  # lutaml carries its own copy of lutaml-model. Old plugins still bring in
  # the separate gem, and metanorma fails to load with both.
  it "resolves without the separate lutaml-model gem" do
    names = Bundler.definition.specs.map(&:name)
    expect(names & %w[lutaml lutaml-model]).to eq(%w[lutaml])
  end

  it "takes a published metanorma with the component stylesheets",
     :aggregate_failures do
    metanorma = Bundler.definition.dependencies
      .find { |dependency| dependency.name == "metanorma" }
    old = Gem::Version.new("3.6.26")
    expect(metanorma.source).to be_nil
    expect(metanorma.requirement.satisfied_by?(old)).to be(false)
  end

  it "relies on metanorma to recover prefixed MathML without pinning moxml",
     :aggregate_failures do
    gems = Bundler.definition.dependencies.to_h { |dep| [dep.name, dep] }
    expect(gems).not_to have_key("moxml")
    expect(gems.fetch("metanorma").requirement)
      .not_to be_satisfied_by(Gem::Version.new("3.6.27"))
  end
end
