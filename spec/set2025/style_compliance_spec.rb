require "spec_helper"
require "tmpdir"

# The card specifies this path for the package and checker integration spec.
RSpec.describe Set2025::StyleSetCheck do # rubocop:disable RSpec/SpecFilePathFormat
  let(:configured_styles) do
    path = File.expand_path(
      "../../reference-docs/gb-set2025/config/styles.config", __dir__
    )
    Nokogiri::XML(File.read(path)) { |config| config.strict.nonet }
      .xpath("//stylename").map { |name| name.text.strip }.uniq
  end

  %w[国家标准_GB-T 国家标准化指导性技术文件_GB-Z 地方标准_DB
     行业标准 企业标准_Q 团体标准_T].each do |template|
    it "accepts #{template} with the real styles.config list" do
      path = File.expand_path(
        "../../data/gb/templates/set2025/#{template}.dotx", __dir__
      )
      package = Set2025::DocxPackage.new(path)

      expect(described_class.violations(package, configured_styles)).to be_empty
    end
  end

  it "rejects foreign paragraph and run styles with the real configuration" do
    package = fixture(paragraph: "ForeignBody", run: "ForeignRun")

    expect(described_class.violations(package, configured_styles))
      .to contain_exactly("Foreign style: ForeignBody",
                          "Foreign style: ForeignRun")
  end

  it "requires definitions for the additional template styles" do
    package = fixture(paragraph: "标准称谓", run: "发布", defined: false)

    expect(described_class.violations(package, configured_styles))
      .to contain_exactly("Missing style definition: 标准称谓",
                          "Missing style definition: 发布")
  end

  context "with unstyled paragraphs" do
    let(:package) do
      fixture(extra_paragraphs: <<~XML)
        <w:p><w:r><w:t>i)first ordered</w:t></w:r></w:p>
        <w:p><w:pPr/><w:r><w:t>ii)second ordered</w:t></w:r></w:p>
        <w:p/>
      XML
    end

    it "rejects every unstyled paragraph, including ordered-list items" do
      expect(described_class.violations(package, %w[Body Emphasis Normal]))
        .to contain_exactly("Missing paragraph style: paragraph 3",
                            "Missing paragraph style: paragraph 4",
                            "Missing paragraph style: paragraph 5")
    end
  end

  def fixture(paragraph: "Body", run: "Emphasis", defined: true, names: {},
              extra_paragraphs: "")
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
          #{extra_paragraphs}
        </w:body>
      </w:document>
    XML
    definitions = <<~XML if defined
      <w:style w:styleId="#{paragraph}" w:type="paragraph"><w:name w:val="#{names.fetch(paragraph, paragraph)}"/></w:style>
      <w:style w:styleId="#{run}" w:type="character"><w:name w:val="#{names.fetch(run, run)}"/></w:style>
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

  it "accepts allowlisted display names when the style IDs differ" do
    package = fixture(names: { "Body" => "标准文件_标准正文",
                               "Emphasis" => "Character emphasis" })

    violations = described_class.violations(package,
                                            ["标准文件_标准正文", "Character emphasis"])

    expect(violations).to be_empty
  end

  it "reports the foreign display name even when its ID is allowlisted" do
    package = fixture(names: { "Body" => "Foreign body" })

    violations = described_class.violations(package, %w[Body Emphasis])

    expect(violations).to eq(["Foreign style: Foreign body"])
  end

  it "names every missing definition even when the style is allowed" do
    package = fixture(defined: false)

    violations = described_class.violations(package, %w[Body Emphasis])

    expect(violations)
      .to contain_exactly("Missing style definition: Body",
                          "Missing style definition: Emphasis")
  end
end
