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
      yield path
    end
  end

  it "reads every paragraph in order, including unstyled paragraphs" do
    fixture(broken: true) do |path|
      package = Set2025::DocxPackage.new(path)
      expect(package.paragraph_sequence).to eq(["Heading", nil, "List", "List",
                                                nil])
    end
  end

  it "reads next-style declarations, including absent values" do
    fixture(broken: false) do |path|
      expect(Set2025::DocxPackage.new(path).next_styles_by_id).to eq(
        "Heading" => "List", "List" => "Normal", "Normal" => nil,
      )
    end
  end

  it "reports missing declarations" do
    fixture(broken: false) do |path|
      expect(described_class.violations(path, { "Normal" => "Normal" }))
        .to include("Style Normal: expected w:next Normal, found (missing)")
    end
  end

  it "accepts an absent w:next when the template has none" do
    fixture(broken: false) do |path|
      expect(described_class.violations(path, { "Normal" => nil })).to be_empty
    end
  end

  it "reports an unexpected w:next without restricting the next paragraph" do
    fixture(broken: false) do |path|
      expect(described_class.violations(path, { "List" => nil }))
        .to contain_exactly("Style List: expected no w:next, found Normal")
    end
  end

  it "accepts the allowed transitions and declarations" do
    fixture(broken: false) do |path|
      expect(described_class.violations(path, chain)).to be_empty
    end
  end

  it "reports the paragraph and the declaration that break the chain" do
    errors = fixture(broken: true) { |p| described_class.violations(p, chain) }
    expect(errors).to contain_exactly(
      "Paragraph 1 (Heading): expected next style List, found Normal",
      "Style Heading: expected w:next List, found Normal",
    )
  end
end
