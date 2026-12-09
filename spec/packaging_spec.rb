require "open3"

RSpec.describe "Gem packaging and dependencies", type: :feature do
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

  it "keeps Gemfile.lock out of the Git index even when absent locally" do
    tracked, status = Open3.capture2("git", "ls-files", "--", "Gemfile.lock")
    expect([status.exitstatus, tracked]).to eq([0, ""])
  end

  it "leaves lockfile ignore rules out of the repository" do
    ignore_file = File.expand_path("../.gitignore", __dir__)
    rules = File.readlines(ignore_file, chomp: true)
    expect(rules).not_to include("/Gemfile.lock", "Gemfile.lock")
  end

  it "declares isodoc as a runtime dependency at the supported floor" do
    gemspec = File.expand_path("../metanorma-gb.gemspec", __dir__)
    dependencies = Gem::Specification.load(gemspec).runtime_dependencies
    expect(dependencies).to include(Gem::Dependency.new("isodoc", "~> 3.7.42"))
  end
end
