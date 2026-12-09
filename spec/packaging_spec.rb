require "open3"

RSpec.describe "Gem packaging and dependencies", type: :feature do
  it "keeps the local Bundler lockfile out of the Git index" do
    tracked, status = Open3.capture2("git", "ls-files", "--", "Gemfile.lock",
                                     chdir: File.expand_path("..", __dir__))
    expect([status.exitstatus, tracked.lines.map(&:chomp)]).to eq([0, []])
  end

  it "keeps root render output out of the Git index" do
    artifacts = %w[test.pdf test.err.html test.pdf.err]
    tracked, status = Open3.capture2("git", "ls-files", "--", *artifacts,
                                     chdir: File.expand_path("..", __dir__))
    expect([status.exitstatus, tracked.lines.map(&:chomp)]).to eq([0, []])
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
end
