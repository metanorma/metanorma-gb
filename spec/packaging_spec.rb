require "bundler"
require "open3"

RSpec.describe "Gem packaging and dependencies", type: :feature do
  it "ignores generated root spec output without tracking it" do
    artifacts = %w[test.doc test.pdf test.pdf.err test.pdf.fo.xml
                   test.presentation.xml test_compliant.html]
    ignored, status = Open3.capture2("git", "check-ignore", "--", *artifacts)
    expect([status.exitstatus, ignored.lines.map(&:chomp).sort])
      .to eq([0, artifacts.sort])
  end

  it "leaves generated root output out of the gem manifest" do
    gemspec = File.expand_path("../metanorma-gb.gemspec", __dir__)
    files = Gem::Specification.load(gemspec).files
    expect(files.grep(/\Atest[._]/)).to be_empty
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
end
