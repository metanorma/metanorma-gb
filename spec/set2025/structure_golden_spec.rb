require "spec_helper"
require "tmpdir"
require_relative "../support/set2025/structure_summary"

# The card specifies the integration spec's filename.
RSpec.describe Set2025::StructureSummary do # rubocop:disable RSpec/SpecFilePathFormat
  let(:document) do
    <<~XML
      <w:document xmlns:w="#{Set2025::DocxPackage::WORD_NAMESPACE}"
                  xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
        <w:body>
          <w:sdt>
            <w:sdtPr><w:alias w:val="Document title"/><w:tag w:val="Title"/></w:sdtPr>
            <w:sdtContent><w:p><w:r><w:t>A title</w:t></w:r></w:p></w:sdtContent>
          </w:sdt>
          <w:p><w:r><w:fldChar w:fldCharType="begin"><w:ffData>
            <w:name w:val="DocumentNumber"/><w:textInput/>
          </w:ffData></w:fldChar></w:r></w:p>
          <w:p><w:pPr><w:sectPr>
            <w:headerReference w:type="default" r:id="rId1"/>
            <w:footerReference w:type="first" r:id="rId2"/>
            <w:pgSz w:w="11906" w:h="16838"/>
            <w:pgMar w:top="1440" w:bottom="1440"/>
          </w:sectPr></w:pPr></w:p>
          <w:sdt><w:sdtPr><w:tag w:val="BodyField"/></w:sdtPr>
            <w:sdtContent><w:p/></w:sdtContent>
          </w:sdt>
          <w:p><w:pPr><w:pStyle w:val="Body"/></w:pPr>
            <w:r><w:rPr><w:rStyle w:val="Emphasis"/></w:rPr><w:t>Body text</w:t></w:r>
          </w:p>
          <w:tbl><w:tblPr><w:tblStyle w:val="Table"/></w:tblPr></w:tbl>
          <w:sectPr><w:pgSz w:w="16838" w:h="11906" w:orient="landscape"/></w:sectPr>
        </w:body>
      </w:document>
    XML
  end
  let(:numbering) do
    <<~XML
      <w:numbering xmlns:w="#{Set2025::DocxPackage::WORD_NAMESPACE}">
        <w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0">
          <w:start w:val="1"/><w:numFmt w:val="decimal"/><w:lvlText w:val="%1."/>
        </w:lvl></w:abstractNum>
        <w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num>
      </w:numbering>
    XML
  end
  let(:golden) { fixture }
  let(:longer) do
    longer = document.sub("Body text", "Different content").sub(
      "<w:tbl>", '<w:p><w:pPr><w:pStyle w:val="Body"/></w:pPr></w:p><w:tbl>'
    )
    fixture(document_xml: longer)
  end
  let(:reduced) do
    fixture(
      document_xml: without(document,
                            "//w:ffData | /w:document/w:body/w:sectPr | " \
                            "//w:rStyle"),
      numbering_xml: without(numbering, "//w:num"),
    )
  end

  def golden_with_closing_field
    closing = document.sub(
      "</w:sectPr></w:pPr></w:p>",
      "</w:sectPr></w:pPr>" \
      '<w:sdt><w:sdtPr><w:tag w:val="ClosingTitle"/></w:sdtPr>' \
      "<w:sdtContent><w:r/></w:sdtContent></w:sdt></w:p>",
    )
    fixture(document_xml: closing)
  end

  def fixture(document_xml: document, numbering_xml: numbering, styles: "")
    Dir.mktmpdir do |dir|
      path = File.join(dir, "fixture.docx")
      Zip::OutputStream.open(path) do |zip|
        parts = {
          "word/document.xml" => document_xml,
          "word/styles.xml" => <<~XML,
            <w:styles xmlns:w="#{Set2025::DocxPackage::WORD_NAMESPACE}">
              #{styles}
            </w:styles>
          XML
          "word/numbering.xml" => numbering_xml,
        }
        parts.compact.each do |name, xml|
          zip.put_next_entry(name)
          zip.write(xml)
        end
      end
      described_class.new(path)
    end
  end

  def styled_cover
    styles = <<~XML
      <w:style w:styleId="Number"><w:name w:val="标准文件_文件编号"/></w:style>
      <w:style w:styleId="Generic"><w:name w:val="封面正文"/></w:style>
    XML
    xml = document.sub("</w:sdt>", <<~XML)
      </w:sdt>
      <w:p><w:pPr><w:pStyle w:val="Number"/></w:pPr></w:p>
      <w:p><w:r><w:t>Unstyled</w:t></w:r></w:p>
      <w:p><w:pPr><w:pStyle w:val="Generic"/></w:pPr></w:p>
    XML
    fixture(document_xml: xml, styles: styles)
  end

  it "reads named cover styles in order alongside form fields" do
    expect(styled_cover.cover_fields)
      .to eq(%w[Title cover/identifier DocumentNumber])
  end

  def without(xml, xpath)
    parsed = Nokogiri::XML(xml)
    parsed.xpath(xpath, Set2025::DocxPackage::NAMESPACES).remove
    parsed.to_xml
  end

  it "accepts the golden compared with itself" do
    expect(golden.differences(golden)).to be_empty
  end

  it "extracts paragraph and body section breaks" do
    expect(golden.sections.size).to eq(2)
  end

  it "ignores renumbered header and footer relationships" do
    renumbered = document.sub("rId1", "rId9").sub("rId2", "rId10")
    candidate = fixture(document_xml: renumbered)

    expect(candidate.differences(golden)).to be_empty
  end

  it "ignores historical section properties in tracked changes" do
    changed = document.sub(
      "</w:sectPr>",
      '<w:sectPrChange w:id="1"><w:sectPr/></w:sectPrChange></w:sectPr>',
    )

    expect(fixture(document_xml: changed).differences(golden)).to be_empty
  end

  def restarted_numbering
    numbering.sub(
      "</w:numbering>",
      '<w:num w:numId="2"><w:abstractNumId w:val="0"/></w:num></w:numbering>',
    )
  end

  it "ignores additional instances of the same numbering definition" do
    candidate = fixture(numbering_xml: restarted_numbering)
    expect(candidate.differences(golden)).to be_empty
  end

  %w[1 2].each do |id|
    it "names lost numbering instance #{id} when an equivalent remains" do
      broken = without(restarted_numbering, "//w:num[@w:numId='#{id}']")
      reference = fixture(numbering_xml: restarted_numbering)

      expect(fixture(numbering_xml: broken).differences(reference))
        .to eq(["Missing numbering definition: num #{id}"])
    end
  end

  it "names a lost legacy form field whose name is empty" do
    unnamed = document.sub('w:val="DocumentNumber"', 'w:val=""')
    broken = fixture(document_xml: without(unnamed, "//w:ffData"))

    expect(broken.differences(fixture(document_xml: unnamed)))
      .to eq(["Missing cover field: unnamed form field"])
  end

  it "extracts both numbering definitions" do
    expect(golden.numbering.keys).to contain_exactly("abstractNum 0", "num 1")
  end

  it "extracts cover fields without including body fields" do
    expect(golden.cover_fields).to contain_exactly("Title", "DocumentNumber")
  end

  it "names a lost cover field in the paragraph ending the cover section" do
    expect(golden.differences(golden_with_closing_field))
      .to eq(["Missing cover field: ClosingTitle"])
  end

  it "counts paragraph, run and table styles" do
    expect(golden.style_usage).to eq("Body" => 1, "Emphasis" => 1, "Table" => 1)
  end

  it "names a lost section" do
    broken = fixture(document_xml: without(document,
                                           "/w:document/w:body/w:sectPr"))

    expect(broken.differences(golden)).to eq(["Missing section: 2"])
  end

  %w[abstractNum num].each do |kind|
    it "names a lost #{kind} definition" do
      broken = fixture(numbering_xml: without(numbering, "//w:#{kind}"))
      name = kind == "num" ? "num 1" : "abstractNum 0"

      expect(broken.differences(golden))
        .to eq(["Missing numbering definition: #{name}"])
    end
  end

  { "sdt" => "Title", "ffData" => "DocumentNumber" }.each do |kind, name|
    it "names a lost #{kind} cover field" do
      broken = fixture(document_xml: without(document, "(//w:#{kind})[1]"))

      expect(broken.differences(golden)).to eq(["Missing cover field: #{name}"])
    end
  end

  it "reports extra sections, numbering definitions, cover fields and styles" do
    expect(golden.differences(reduced)).to contain_exactly(
      "Extra section: 2", "Extra numbering definition: num 1",
      "Extra cover field: DocumentNumber", "Extra style: Emphasis"
    )
  end

  it "counts repeated style uses" do
    expect(longer.style_usage["Body"]).to eq(2)
  end

  it "ignores document text and differences in style usage counts" do
    expect(longer.differences(golden)).to be_empty
  end

  it "names styles no longer used" do
    broken = fixture(document_xml: without(document,
                                           "//w:pStyle | //w:tblStyle"))

    expect(broken.differences(golden)).to contain_exactly(
      "Missing style: Body", "Missing style: Table"
    )
  end

  %w[pgSz pgMar headerReference footerReference].each do |property|
    it "detects a lost section #{property}" do
      broken = fixture(document_xml: without(document, "(//w:#{property})[1]"))

      expect(broken.differences(golden)).to contain_exactly(
        "Missing section: 1", "Extra section: 1"
      )
    end
  end

  it "detects changed numbering properties even when the IDs remain" do
    broken = fixture(numbering_xml: numbering.sub("decimal", "bullet"))

    expect(broken.differences(golden)).to contain_exactly(
      "Missing numbering definition: abstractNum 0",
      "Extra numbering definition: abstractNum 0",
    )
  end

  it "handles a missing optional numbering part" do
    candidate = fixture(numbering_xml: nil)

    expect(candidate.differences(golden)).to contain_exactly(
      "Missing numbering definition: abstractNum 0",
      "Missing numbering definition: num 1",
    )
  end

  it "accepts two documents without numbering" do
    expect(fixture(numbering_xml: nil).differences(fixture(numbering_xml: nil)))
      .to be_empty
  end

  it "does not collapse repeated identical sections" do
    section = Nokogiri::XML(document).at_xpath("//w:body/w:sectPr")
    repeated = document.sub("</w:body>", "#{section.to_xml}</w:body>")
    candidate = fixture(document_xml: repeated)

    expect(golden.differences(candidate)).to eq(["Missing section: 3"])
  end

  it "ignores XML prefixes, whitespace and editing-session IDs" do
    equivalent = document.gsub("w:", "word:")
      .sub("xmlns:w=", "xmlns:word=").sub(
        "<word:sectPr>", '<word:sectPr word:rsidR="1234">'
      )

    expect(fixture(document_xml: equivalent).differences(golden)).to be_empty
  end

  it "stops collecting cover fields at an explicit page break" do
    paged = document.sub("<w:sdt>",
                         '<w:p><w:r><w:br w:type="page"/></w:r></w:p><w:sdt>')

    expect(fixture(document_xml: paged).cover_fields).to be_empty
  end

  it "honours page breaks before a paragraph" do
    paged = document.sub("<w:p>", "<w:p><w:pPr><w:pageBreakBefore/></w:pPr>")

    expect(fixture(document_xml: paged).cover_fields).to eq(["Title"])
  end

  it "ignores disabled page breaks before a paragraph" do
    paged = document.sub("<w:p>",
                         '<w:p><w:pPr><w:pageBreakBefore w:val="0"/></w:pPr>')

    expect(fixture(document_xml: paged).differences(golden)).to be_empty
  end
end
