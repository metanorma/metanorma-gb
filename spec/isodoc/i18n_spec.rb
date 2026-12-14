require "spec_helper"

RSpec.describe IsoDoc::Gb::PresentationXMLConvert do # rubocop:disable RSpec/SpecFilePathFormat
  def continued_string(lang, script)
    input = <<~INPUT
      <gb-standard xmlns="http://riboseinc.com/gbstandard">
        <bibdata>
          <language>#{lang}</language>
          <script>#{script}</script>
        </bibdata>
        <sections><clause id="A"><title>Clause</title></clause></sections>
      </gb-standard>
    INPUT
    out = IsoDoc::Gb::PresentationXMLConvert.new({})
      .convert("test", input, true)
    Nokogiri::XML(out).at(
      "//xmlns:localized-strings/xmlns:localized-string[@key = 'continued']",
    )
  end

  it "localizes 'continued' as 续 for zh" do
    expect(continued_string("zh", "Hans")&.text).to eq "续"
  end

  it "localizes 'continued' as 'continued' for en" do
    expect(continued_string("en", "Latn")&.text).to eq "continued"
  end
end
