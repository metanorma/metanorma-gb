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

  def national_template_path
    template = Metanorma::Gb::Presentation::Set2025.template_for("national", "recommended")
    File.join(Metanorma::Gb::Presentation::Set2025::TEMPLATES_DIR, template.file)
  end

  def heading_fixture(names, broken_declaration: false)
    path = national_template_path
    package = Set2025::DocxPackage.new(path)
    ids = package.style_names_by_id.invert
    chain = template_chain(package)
    styles = template_styles(path, ids.fetch(names.first), broken_declaration)
    document = heading_document(names, ids)
    with_heading_package(document, styles) do |output|
      yield described_class.violations(output, chain)
    end
  end

  def template_chain(package)
    path = File.expand_path(
      "../../reference-docs/gb-set2025/config/styles.config", __dir__
    )
    managed = Nokogiri::XML(File.read(path))
      .xpath("/config/item/stylename").map(&:text).grep(/章标题|条标题|列项|级项/)
    package.next_styles_by_id.select do |id, _|
      managed.include?(package.style_names_by_id[id])
    end
  end

  def template_styles(path, heading, broken)
    styles = Zip::File.open(path) { |zip| zip.read("word/styles.xml") }
    return styles unless broken

    xml = Nokogiri::XML(styles)
    xml.at_xpath("//w:style[@w:styleId='#{heading}']/w:next",
                 Set2025::DocxPackage::NAMESPACES)["w:val"] = "Normal"
    xml.to_xml
  end

  def heading_document(names, ids)
    paragraphs = names.map do |name|
      %(<w:p><w:pPr><w:pStyle w:val="#{ids.fetch(name)}"/></w:pPr></w:p>)
    end.join
    <<~XML
      <w:document xmlns:w="#{Set2025::DocxPackage::WORD_NAMESPACE}">
        <w:body>#{paragraphs}</w:body>
      </w:document>
    XML
  end

  def with_heading_package(document, styles)
    Dir.mktmpdir do |dir|
      output = File.join(dir, "headings.docx")
      Zip::OutputStream.open(output) do |zip|
        zip.put_next_entry("word/document.xml")
        zip.write(document)
        zip.put_next_entry("word/styles.xml")
        zip.write(styles)
      end
      yield output
    end
  end

  it "accepts chapter and nested subclause headings with the template chain" do
    heading_fixture(%w[标准文件_章标题 标准文件_一级条标题
                       标准文件_二级条标题 标准文件_段]) do |errors|
      expect(errors).to be_empty
    end
  end

  it "still checks w:next declarations when a child heading follows" do
    heading_fixture(%w[标准文件_章标题 标准文件_一级条标题 标准文件_段],
                    broken_declaration: true) do |errors|
      expect(errors).to eq(["Style affc: expected w:next affffb, found Normal"])
    end
  end

  it "does not accept skipped heading levels" do
    heading_fixture(%w[标准文件_章标题 标准文件_二级条标题 标准文件_段]) do |errors|
      expect(errors).to contain_exactly(
        a_string_matching(/Paragraph 1 .*expected next style/),
      )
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
