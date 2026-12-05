lib = File.expand_path("../lib", __FILE__)
$LOAD_PATH.unshift(lib) unless $LOAD_PATH.include?(lib)
require "metanorma/gb/version"

Gem::Specification.new do |spec|
  spec.name          = "metanorma-gb"
  spec.version       = Metanorma::Gb::VERSION
  spec.authors       = ["Ribose Inc."]
  spec.email         = ["open.source@ribose.com"]

  spec.summary       = "metanorma-gb lets you write GB standards in AsciiDoc."
  spec.description   = <<~DESCRIPTION
    metanorma-gb lets you write GB standards (Chinese national standards)
    in AsciiDoc syntax.

    This gem is in active development.

    Formerly known as asciidoctor-gb.
  DESCRIPTION

  spec.homepage      = "https://github.com/metanorma/metanorma-gb"
  spec.license       = "BSD-2-Clause"

  spec_outputs = %w[test.doc test.pdf test.pdf.err test.pdf.fo.xml
                    test.presentation.xml test_compliant.html]
  spec.files         = `git ls-files -z`.split("\x0").reject do |f|
    spec_outputs.include?(f) ||
      f.match?(%r{^(test|spec|features|reference-docs)/})
  end
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
  spec.required_ruby_version = Gem::Requirement.new(">= 3.3.0")

  spec.add_dependency "metanorma-iso", "~> 3.5.50"
  spec.add_dependency "rhoella", "~> 0.3.0"
  spec.add_dependency "gb-agencies", "~> 0.0.4"
  spec.add_dependency "htmlentities", "~> 4.3.4"
end
