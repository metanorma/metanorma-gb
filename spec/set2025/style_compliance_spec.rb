require "spec_helper"
require "tmpdir"

# The card specifies this path for the package and checker integration spec.
RSpec.describe Set2025::StyleSetCheck do # rubocop:disable RSpec/SpecFilePathFormat
  def fixture(paragraph: "Body", run: "Emphasis", defined: true)
    namespace = Set2025::DocxPackage::WORD_NAMESPACE
    document = <<~XML
      <w:document xmlns:w="#{namespace}">
        <w:body>
          <w:p>
            <w:pPr><w:pStyle w:val="#{paragraph}"/></w:pPr>
            <w:r><w:t>Plain text</w:t></w:r>
            <w:r><w:rPr><w:rStyle w:val="#{run}"/></w:rPr><w:t>Styled text</w:t></w:r>
          </w:p>
          <w:p>
            <w:pPr><w:pStyle w:val="#{paragraph}"/></w:pPr>
            <w:r><w:rPr><w:rStyle w:val="#{run}"/></w:rPr><w:t>More text</w:t></w:r>
          </w:p>
        </w:body>
      </w:document>
    XML
    definitions = <<~XML if defined
      <w:style w:styleId="#{paragraph}" w:type="paragraph"/>
      <w:style w:styleId="#{run}" w:type="character"/>
    XML
    styles = <<~XML
      <w:styles xmlns:w="#{namespace}">
        #{definitions}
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

  it "reads style references in order, including repeated uses" do
    package = fixture

    expect(package).to have_attributes(paragraph_styles: %w[Body Body],
                                       run_styles: %w[Emphasis Emphasis],
                                       defined_styles: %w[Body Emphasis])
  end

  it "accepts allowed styles defined in the package" do
    package = fixture

    expect(described_class.violations(package,
                                      %w[Body Emphasis])).to be_empty
  end

  it "names every foreign style even when it is defined" do
    package = fixture(paragraph: "ForeignBody", run: "ForeignRun")

    violations = described_class.violations(package, %w[Body Emphasis])

    expect(violations)
      .to contain_exactly("Foreign style: ForeignBody",
                          "Foreign style: ForeignRun")
  end

  it "names every missing definition even when the style is allowed" do
    package = fixture(defined: false)

    violations = described_class.violations(package, %w[Body Emphasis])

    expect(violations)
      .to contain_exactly("Missing style definition: Body",
                          "Missing style definition: Emphasis")
  end
end
