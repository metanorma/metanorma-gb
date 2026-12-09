require "spec_helper"
require "tmpdir"
require_relative "../support/set2025/next_style_chain"

RSpec.describe Set2025::NextStyleChain do
  let(:chain) { { "Heading" => "List", "List" => %w[List Normal] } }

  def fixture(broken:)
    namespace = Set2025::DocxPackage::WORD_NAMESPACE
    list = '<w:p><w:pPr><w:pStyle w:val="List"/></w:pPr></w:p>'
    document = <<~XML
      <w:document xmlns:w="#{namespace}">
        <w:body>
          <w:p><w:pPr><w:pStyle w:val="Heading"/></w:pPr></w:p>
          #{'<w:p/>' if broken}
          #{list}
          #{list}
          <w:p/>
        </w:body>
      </w:document>
    XML
    styles = <<~XML
      <w:styles xmlns:w="#{namespace}">
        <w:style w:type="paragraph" w:styleId="Heading">
          <w:next w:val="#{broken ? 'Normal' : 'List'}"/>
        </w:style>
        <w:style w:type="paragraph" w:styleId="List"><w:next w:val="Normal"/></w:style>
        <w:style w:type="paragraph" w:styleId="Normal"/>
      </w:styles>
    XML

    Dir.mktmpdir do |dir|
      path = File.join(dir, "fixture.docx")
      Zip::OutputStream.open(path) do |zip|
        zip.put_next_entry("word/document.xml")
        zip.write(document)
        zip.put_next_entry("word/styles.xml")
        zip.write(styles)
      end
      Set2025::DocxPackage.new(path)
    end
  end

  it "reads unstyled paragraphs and missing declarations" do
    expect(fixture(broken: false)).to have_attributes(
      paragraph_sequence: ["Heading", "List", "List", nil],
      next_styles_by_id: { "Heading" => "List",
                           "List" => "Normal", "Normal" => nil },
    )
  end

  it "accepts the allowed transitions and declarations" do
    expect(described_class.violations(fixture(broken: false),
                                      chain)).to be_empty
  end

  it "reports the paragraph and the declaration that break the chain" do
    package = fixture(broken: true)

    expect(described_class.violations(package, chain)).to contain_exactly(
      "Paragraph 1 (Heading): expected next style List, found Normal",
      "Style Heading: expected w:next List, found Normal",
    )
  end
end
