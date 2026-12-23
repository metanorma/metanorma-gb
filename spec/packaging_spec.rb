require "open3"

RSpec.describe "Gem packaging and dependencies", type: :feature do
  it "ignores generated root spec output without tracking it" do
    artifacts = %w[test.doc test.pdf test.pdf.err test.pdf.fo.xml
                   test.presentation.xml test_compliant.html
                   test.diagnostics.json spec/assets/xref_error.html
                   spec/assets/xref_error.diagnostics.json]
    ignored, status = Open3.capture2("git", "check-ignore", "--", *artifacts)
    expect([status.exitstatus, ignored.lines.map(&:chomp).sort])
      .to eq([0, artifacts.sort])
  end

  it "excludes generated output and reference documents from the gem" do
    gemspec = File.expand_path("../metanorma-gb.gemspec", __dir__)
    files = Gem::Specification.load(gemspec).files
    expect(files.grep(%r{\A(?:test[._]|reference-docs/)})).to be_empty
  end

  # validate_spec.rb deletes every spec/assets/xref_error* output but the
  # .adoc source after it runs, so tracked outputs leave the tree dirty.
  it "tracks only the source of the xref_error validation sample" do
    root = File.expand_path("..", __dir__)
    tracked, status = Open3.capture2("git", "-C", root, "ls-files", "--",
                                     "spec/assets/xref_error*")
    expect([status.exitstatus, tracked.lines.map(&:chomp)])
      .to eq([0, ["spec/assets/xref_error.adoc"]])
  end

  it "leaves the lockfile out of the source changes shipped to CI" do
    root = File.expand_path("..", __dir__)
    tracked, status = Open3.capture2("git", "-C", root, "ls-files", "--",
                                     "Gemfile.lock")
    present = !tracked.empty? && File.exist?(File.join(root, "Gemfile.lock"))
    expect([status.exitstatus, present]).to eq([0, false])
  end

  it "declares the consolidated metanorma gem at the supported floor" do
    gemspec = File.expand_path("../metanorma-gb.gemspec", __dir__)
    dependencies = Gem::Specification.load(gemspec).runtime_dependencies
    expect(dependencies).to include(Gem::Dependency.new("metanorma", "~> 3.6.0"))
  end

  # rhoella 0.3.70 and 0.3.71 raise Ractor::Error on require under Ruby 3.4,
  # so no spec that loads metanorma/isodoc can run with them.
  it "keeps rhoella above the releases that fail to load on Ruby 3.4" do
    path = File.expand_path("../metanorma-gb.gemspec", __dir__)
    rhoella = Gem::Specification.load(path).dependencies
      .find { |dep| dep.name == "rhoella" }
    expect(%w[0.3.69 0.3.70 0.3.71 0.3.72 0.3.80]
      .select { |v| rhoella.match?("rhoella", v) }).to eq(%w[0.3.72 0.3.80])
  end
end
