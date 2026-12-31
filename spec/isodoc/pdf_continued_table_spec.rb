# frozen_string_literal: true

require "spec_helper"
require "open3"
require "tmpdir"

RSpec.describe Metanorma::Gb::PdfConvert do # rubocop:disable RSpec/SpecFilePathFormat
  let(:document) do
    rows = (1..80).map { |i| "<tr><td>Sample #{i}</td></tr>" }
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="gb">
        <bibdata type="standard">
          <title language="en" type="title-main">Cotton linter</title>
          <docidentifier type="gb">GB/T 20223</docidentifier>
          <language current="true">en</language>
          <script current="true">Latn</script>
          <ext><doctype>standard</doctype></ext>
        </bibdata>
        <sections><clause id="scope"><title>Scope</title>
          <table id="samples"><name>Specimens</name>
            <thead><tr><th>Sample ID</th></tr></thead>
            <tbody>#{rows.join}</tbody>
          </table>
        </clause></sections>
      </metanorma>
    XML
  end

  def pdf_pages
    Dir.mktmpdir("gb-continued-table") do |dir|
      input = File.join(dir, "samples.presentation.xml")
      output = File.join(dir, "samples.pdf")
      xml = Metanorma::Gb::Presentation::XMLConvert.new({}).convert(input, document,
                                                               true)
      described_class.new({}).convert(input, xml, false, output)
      text, error, status = Open3.capture3("pdftotext", "-layout", output, "-")
      raise error unless status.success?

      text.split("\f")
    end
  end

  it "prints Table 1 (continued) above each repeated header",
     :aggregate_failures do
    pages = pdf_pages.grep(/Sample \d/)
    expect(pages.size).to be > 1
    expect(pages.first).to include("Specimens", "Sample ID")
    expect(pages.first).not_to include("(continued)")
    expect(pages.drop(1)).to all(match(/Table 1 \(continued\)\s+Sample ID/))
  end
end
