require "bundler"
require "open3"

RSpec.describe "Gem packaging and dependencies", type: :feature do
  let(:main_requirements) do
    {
      "kaleidl" => "~> 0.1", "leptris" => "~> 1.9.384",
      "lutaml-model" => "~> 0.8", "metanorma-core" => "~> 0.2.7",
      "metanorma-document" => "~> 0.5.15", "moxml" => "~> 0.5",
      "pubid" => "~> 2.0", "sassc-embedded" => "~> 1.80"
    }
  end

  it "ignores generated root spec output without tracking it" do
    artifacts = %w[test.doc test.pdf test.pdf.err test.pdf.fo.xml
                   test.presentation.xml test_compliant.html]
    ignored, status = Open3.capture2("git", "check-ignore", "--", *artifacts)
    expect([status.exitstatus, ignored.lines.map(&:chomp).sort])
      .to eq([0, artifacts.sort])
  end

  it "excludes generated output and reference documents from the gem" do
    gemspec = File.expand_path("../metanorma-gb.gemspec", __dir__)
    files = Gem::Specification.load(gemspec).files
    expect(files.grep(%r{\A(?:test[._]|reference-docs/)})).to be_empty
  end

  it "leaves the lockfile out of the source changes shipped to CI" do
    root = File.expand_path("..", __dir__)
    tracked, status = Open3.capture2("git", "-C", root, "ls-files", "--",
                                     "Gemfile.lock")
    present = !tracked.empty? && File.exist?(File.join(root, "Gemfile.lock"))
    expect([status.exitstatus, present]).to eq([0, false])
  end

  it "declares isodoc as a runtime dependency at the supported floor" do
    gemspec = File.expand_path("../metanorma-gb.gemspec", __dir__)
    dependencies = Gem::Specification.load(gemspec).runtime_dependencies
    expect(dependencies).to include(Gem::Dependency.new("isodoc", "~> 3.7.42"))
  end

  def bundle_requirements
    Bundler.definition.dependencies.to_h do |dependency|
      [dependency.name, dependency.requirement.to_s]
    end
  end

  it "preserves main's dependency requirements in the development bundle" do
    expect(bundle_requirements).to include("metanorma-standoc" => "~> 3.5.42",
                                           "isodoc" => "~> 3.7.9",
                                           "relaton" => "~> 3.1.8")
  end

  it "preserves main's released dependency constraints" do
    expect(bundle_requirements).to include(main_requirements)
  end
end
