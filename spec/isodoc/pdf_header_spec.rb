# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

# rubocop:disable RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::PdfConvert do
  # rubocop:enable RSpec/SpecFilePathFormat
  def header_text(identifier, copyright = "")
    Dir.mktmpdir("gb-pdf-header") do |dir|
      input = File.join(dir, "standard.presentation.xml")
      output = File.join(dir, "standard.pdf")
      xml = <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <bibdata type="standard">
            <title language="zh" type="title-main">棉短绒</title>
            <docidentifier type="gb">#{identifier}</docidentifier>
            <language current="true">zh</language>
            <script current="true">Hans</script>
            #{copyright}
            <ext><doctype>standard</doctype></ext>
          </bibdata>
          <sections>
            <clause id="scope"><title>1 范围</title><p>本文件规定棉短绒的要求。</p></clause>
          </sections>
        </metanorma>
      XML
      described_class.new({}).convert(input, xml, false, output)
      Nokogiri::XML(File.read("#{output}.fo.xml")).at_xpath(
        "//fo:page-sequence[@master-reference='document']/" \
        "fo:static-content[@flow-name='header']",
        "fo" => "http://www.w3.org/1999/XSL/Format",
      ).text
    end
  end

  before do
    allow(Mn2pdf).to receive(:convert).and_wrap_original do |convert, *args|
      args.last["--debug"] = ""
      convert.call(*args)
    end
  end

  let(:copyright) { "<copyright><from>2026</from></copyright>" }

  it "prints the year in a published identifier only once" do
    expect(header_text("GB/T 20223—2026", copyright)).to eq("GB/T 20223—2026")
  end

  it "appends the copyright year to a draft identifier" do
    expect(header_text("GB/T 20223", copyright)).to eq("GB/T 20223—2026")
  end

  it "prints the identifier alone when the copyright year is absent" do
    expect(header_text("GB/T 20223")).to eq("GB/T 20223")
  end
end
