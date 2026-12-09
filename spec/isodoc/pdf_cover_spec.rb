# frozen_string_literal: true

require "spec_helper"
require "tmpdir"

# The task requires this integration spec at spec/isodoc/pdf_cover_spec.rb.
# rubocop:disable RSpec/SpecFilePathFormat
RSpec.describe IsoDoc::Gb::PdfConvert do
  # rubocop:enable RSpec/SpecFilePathFormat
  let(:directory) { Dir.mktmpdir("gb-pdf-cover") }
  let(:input) { File.join(directory, "draft.presentation.xml") }
  let(:output) { File.join(directory, "draft.pdf") }
  let(:cover_text) do
    fo = Nokogiri::XML(File.read("#{output}.fo.xml"))
    fo.at_xpath("//fo:page-sequence[@master-reference='cover']",
                "fo" => "http://www.w3.org/1999/XSL/Format").text
  end

  let(:national_draft) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <bibdata type="standard">
          <title language="zh" type="title-main">棉短绒</title>
          <title language="en" type="title-main">Cotton linter</title>
          <docidentifier type="gb">GB/T 20223</docidentifier>
          <date type="issued"><on>2026-12-20</on></date>
          <date type="implemented"><on>2027-07-01</on></date>
          <language current="true">zh</language>
          <script current="true">Hans</script>
          <status><stage abbreviation="征求意见稿">30</stage></status>
          <ext>
            <doctype>standard</doctype>
            <gbtype>
              <gbscope>national</gbscope>
              <gbprefix>GB</gbprefix>
              <gbmandate>recommended</gbmandate>
              <gbtopic>basic</gbtopic>
            </gbtype>
            <ics><code>59.060.10</code></ics>
            <ccs>W11</ccs>
          </ext>
        </bibdata>
        <sections>
          <clause id="scope"><title>1 范围</title><p id="scope-text">本文件规定棉短绒的要求。</p></clause>
        </sections>
      </metanorma>
    XML
  end

  before do
    # Retain the real renderer's FO, independently of PDF font encoding.
    allow(Mn2pdf).to receive(:convert).and_wrap_original do |convert, *args|
      args.last["--debug"] = ""
      convert.call(*args)
    end
    described_class.new({}).convert(input, national_draft, false, output)
  end

  after { FileUtils.remove_entry(directory) }

  it "renders a national draft's cover fields", :aggregate_failures do
    expect(File.binread(output, 5)).to eq("%PDF-")
    expect(cover_text).to include("GB/T 20223", "棉短绒", "Cotton linter",
                                  "2026-12-20 发布", "2027-07-01 实施",
                                  "征求意见稿")
  end

  it "carries the renamed national emblem title into the cover FO" do
    expect(cover_text).to include("gb-emblem-gb")
  end
end
