require "open3"

RSpec.describe "Gem packaging and dependencies", type: :feature do
  let(:gemspec) do
    path = File.expand_path("../metanorma-gb.gemspec", __dir__)
    Gem::Specification.load(path)
  end

  it "ignores generated root spec output without tracking it" do
    artifacts = %w[test.doc test.pdf test.pdf.err test.pdf.fo.xml
                   test.presentation.xml test_compliant.html]
    ignored, status = Open3.capture2("git", "check-ignore", "--", *artifacts)
    expect([status.exitstatus, ignored.lines.map(&:chomp).sort])
      .to eq([0, artifacts.sort])
  end

  it "excludes generated output and reference documents from the gem" do
    expect(gemspec.files.grep(%r{\A(?:test[._]|reference-docs/)})).to be_empty
  end

  it "leaves the lockfile out of the source changes shipped to CI" do
    root = File.expand_path("..", __dir__)
    tracked, status = Open3.capture2("git", "-C", root, "ls-files", "--",
                                     "Gemfile.lock")
    present = !tracked.empty? && File.exist?(File.join(root, "Gemfile.lock"))
    expect([status.exitstatus, present]).to eq([0, false])
  end

  it "declares the consolidated metanorma gem at the supported floor" do
    expect(gemspec.runtime_dependencies)
      .to include(Gem::Dependency.new("metanorma", "~> 3.6.0"))
  end

  it "requires metanorma-iso with DOCX figure paragraph and list support" do
    expect(gemspec.runtime_dependencies)
      .to include(Gem::Dependency.new("metanorma-iso", "~> 3.5.75"))
  end
end
