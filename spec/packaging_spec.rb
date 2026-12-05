require "bundler"

RSpec.describe "Gem packaging and dependencies", type: :feature do
  def specification_for(files)
    gemspec = File.expand_path("../metanorma-gb.gemspec", __dir__)
    context = Object.new
    context.define_singleton_method(:`) { |_command| files.join("\0") }
    context.instance_eval(File.read(gemspec), gemspec, 1)
  end

  it "excludes generated root spec output from the gem package" do
    artifacts = %w[test.doc test.pdf test.pdf.err test.pdf.fo.xml
                   test.presentation.xml test_compliant.html]
    library = "lib/metanorma-gb.rb"
    expect(specification_for(artifacts + [library]).files).to eq([library])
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
