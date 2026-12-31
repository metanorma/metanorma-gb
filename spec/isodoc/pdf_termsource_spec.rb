# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

# rubocop:disable RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::PdfConvert do
  # rubocop:enable RSpec/SpecFilePathFormat
  def semantic(source)
    Asciidoctor.convert(<<~ADOC, backend: :gb, header_footer: true)
      = Term source test
      :language: zh
      :docfile: test.adoc
      :docnumber: 123
      :mandate: recommended
      :nodoc:
      :novalid:
      :no-isobib:

      == Scope

      See <<ref1>>.

      [bibliography]
      == Normative references

      * [[[ref1,GB/T 1.1—2020]]], _标准化工作导则_

      == Terms and definitions

      === sample

      A sample definition.

      [.source]
      #{source}
    ADOC
  end

  before do
    allow(Mn2pdf).to receive(:convert).and_wrap_original do |convert, *args|
      args.last["--debug"] = ""
      convert.call(*args)
    end
  end

  def render_source(source)
    Dir.mktmpdir("gb-pdf-termsource") do |dir|
      input = File.join(dir, "test.presentation.xml")
      output = File.join(dir, "test.pdf")
      presentation = Metanorma::Gb::Presentation::XMLConvert.new({})
        .convert(input, semantic(source), true)
      described_class.new({}).convert(input, presentation, false, output)
      document = Nokogiri::XML(File.read("#{output}.fo.xml"))
      expect_source_text(document, source)
      yield document, File.binread(output)
    end
  end

  def expect_source_text(document, source)
    term = document.at_xpath("//*[@id='term-sample']")
    expect(term.text).to include("［来源：", "GB/T\u00a01.1—2020")
    source.include?("clause=") and
      expect(term.text.split("［来源：").last).to include("3.1")
  end

  def expect_source_links(document)
    ns = { "fo" => "http://www.w3.org/1999/XSL/Format" }
    invalid = "//fo:basic-link[not(normalize-space(@internal-destination)) " \
              "and not(normalize-space(@external-destination))]"
    expect(document.xpath(invalid, ns)).to be_empty

    expect(document.xpath("//fo:basic-link[@internal-destination='ref1']", ns)
      .size).to be >= 2
  end

  ["<<ref1>>", "<<ref1,clause=3.1>>"].each do |source|
    it "renders a term source citing #{source}", :aggregate_failures do
      render_source(source) do |fo, pdf|
        expect_source_links(fo)
        expect(pdf).to start_with("%PDF-")
        expect(pdf).to include("%%EOF")
      end
    end
  end
end
