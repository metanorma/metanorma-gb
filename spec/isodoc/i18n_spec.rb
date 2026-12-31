require "spec_helper"

RSpec.describe Metanorma::Gb::Presentation::XMLConvert do # rubocop:disable RSpec/SpecFilePathFormat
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
    out = Metanorma::Gb::Presentation::XMLConvert.new({})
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

  def english_doctypes(doctype)
    input = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="gb">
        <bibdata type="standard">
          <language>en</language><script>Latn</script>
          <ext><doctype>#{doctype}</doctype></ext>
        </bibdata>
        <sections><clause id="A"><title>Clause</title></clause></sections>
      </metanorma>
    XML
    output = described_class.new({}).convert("test", input, true)
    Nokogiri::XML(output).xpath("//xmlns:bibdata/xmlns:ext/xmlns:doctype")
  end

  {
    "recommendation" => "ISO Recommendation",
    "technical-report" => "Technical Report",
    "international-standard" => "International Standard",
    "guide" => "Guide",
    "amendment" => "Amendment",
    "drafting-explanation" => "Drafting explanation",
  }.each do |doctype, label|
    it "localizes the English #{doctype} doctype in presentation XML" do
      doctypes = english_doctypes(doctype)
      expect(doctypes.map { |node| [node["language"], node.text] })
        .to eq([["", doctype], ["en", label]])
    end
  end
end
