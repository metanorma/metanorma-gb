# frozen_string_literal: true

require "spec_helper"
require "tempfile"

RSpec.describe Metanorma::Gb::Processor do
  let(:processor) { described_class.new }

  it "reads the document language and script from the presentation XML" do
    file = Tempfile.new(["pres", ".xml"])
    file.write("<metanorma><bibdata><language current='true'>zh</language>" \
               "<script current='true'>Hans</script></bibdata></metanorma>")
    file.close
    expect(processor.html_language_script(file.path, {})).to eq %w(zh Hans)
  ensure
    file.unlink
  end

  it "prefers explicit options over the XML" do
    expect(processor.html_language_script("missing.xml",
                                          language: "en", script: "Latn"))
      .to eq %w(en Latn)
  end
end
