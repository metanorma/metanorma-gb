# frozen_string_literal: true

require "spec_helper"
require "tmpdir"
require_relative "../support/set2025/next_style_chain"
require_relative "../support/set2025/structure_summary"

# Keep the end-to-end check alongside the SET 2025 package checks.
RSpec.describe Metanorma::Compile do # rubocop:disable RSpec/SpecFilePathFormat
  let(:managed_styles) do
    path = File.expand_path(
      "../../reference-docs/gb-set2025/config/styles.config", __dir__
    )
    Nokogiri::XML(File.read(path)) { |config| config.strict.nonet }
      .xpath("/config/item/stylename").map(&:text)
  end

  def template_path(scope, mandate)
    template = Metanorma::Gb::Presentation::Set2025.template_for(scope, mandate)
    File.join(Metanorma::Gb::Presentation::Set2025::TEMPLATES_DIR, template.file)
  end

  def allowed_styles(scope, mandate)
    path = template_path(scope, mandate)
    # styles.config lists the tool-managed subset; cover and built-in styles
    # also belong to the shipped template (see the reference README).
    managed_styles | Set2025::DocxPackage.new(path).style_names_by_id.values
  end

  def expect_metadata(xml, scope, mandate)
    xml.remove_namespaces!
    expect(xml.at_xpath("//gbtype/gbscope").text).to eq(scope)
    expect(xml.at_xpath("//gbtype/gbmandate").text).to eq(mandate)
  end

  def next_style_chain(scope, mandate)
    path = template_path(scope, mandate)
    package = Set2025::DocxPackage.new(path)
    names = managed_styles.grep(/章标题|条标题|列项|级项/)
    package.next_styles_by_id.select do |id, _successor|
      names.include?(package.style_names_by_id[id])
    end
  end

  def expect_next_style_chain(scope, mandate)
    violations = Set2025::NextStyleChain.violations(
      "sample.docx", next_style_chain(scope, mandate)
    )
    expect(violations).to be_empty
  end

  def expect_document(package, document, scope, mandate)
    expect(document.xpath("//w:body//w:t").map(&:text)).to include(
      "Sample foreword.", "Sample #{scope} #{mandate} body."
    )
    expect(package.paragraph_styles).not_to be_empty
    expect(Set2025::StyleSetCheck.violations(package,
                                             allowed_styles(scope, mandate)))
      .to be_empty
  end

  def sample(scope, prefix, mandate, front_matter: true)
    <<~ADOC
      = Sample standard
      :docnumber: 12345
      :copyright-year: 2025
      :language: zh
      :script: Hans
      :library-ics: 35.040
      :library-ccs: L 80
      :published-date: 2025-06-01
      :implemented-date: 2026-01-01
      :title-main-en: Sample standard
      :title-main-zh: 示例标准
      :scope: #{scope}
      :prefix: #{prefix}
      :mandate: #{mandate}
      :toclevels-doc: #{front_matter ? 3 : 0}
      :novalid:
      :no-isobib:

      #{"== Foreword\n\nSample foreword." if front_matter}

      == Scope

      Sample #{scope} #{mandate} body.
    ADOC
  end

  def references_and_terms_sample(scope, prefix, mandate)
    <<~ADOC
      #{sample(scope, prefix, mandate)}

      [bibliography]
      == Normative references

      * [[[ref1,GB/T 1234-2025]]], First reference
      * [[[ref2,GB/T 5678-2025]]], Second reference

      == Terms and definitions

      === widget
      alt:[gizmo]

      First definition.

      [.source]
      <<ref1>>

      NOTE: A note.

      === gadget

      Second definition.
    ADOC
  end

  def expect_references_and_terms(scope, prefix, mandate)
    source = references_and_terms_sample(scope, prefix, mandate)
    compile_sample(source) do |package, document, _xml|
      expect(paragraph_texts(document)).to include(
        "3.1", "widget", "gizmo", "First definition.",
        "3.2", "gadget", "Second definition."
      )
      expect(document.xpath("//w:body//w:t").text)
        .to include("First reference", "Second reference", "来源：", "A note.")
      expect_document(package, document, scope, mandate)
      expect_next_style_chain(scope, mandate)
    end
  end

  def compile_docx(source)
    File.write("sample.adoc", source)
    Metanorma::Compile.new.compile(
      "sample.adoc", type: "gb", extension_keys: %i[xml docx],
                     agree_to_terms: true
    )
  end

  def compile_sample(source)
    Dir.mktmpdir("gb-set2025") do |dir|
      Dir.chdir(dir) do
        compile_docx(source)
        return Set2025::StructureSummary.new("sample.docx") unless block_given?

        package = Set2025::DocxPackage.new("sample.docx")
        Zip::File.open("sample.docx") do |zip|
          document = Nokogiri::XML(zip.read("word/document.xml")) do |config|
            config.strict.nonet
          end
          yield package, document, Nokogiri::XML(File.read("sample.xml")), zip
        end
      end
    end
  end

  def expect_sample(scope, prefix, mandate)
    source = sample(scope, prefix, mandate)
    compile_sample(source) do |package, document, xml, zip|
      expect_cover(document, scope)
      expect_artwork(zip, document) if scope == "national"
      expect_metadata(xml, scope, mandate)
      expect_document(package, document, scope, mandate)
      expect_next_style_chain(scope, mandate)
    end
  end

  def expect_cover(document, scope)
    cover = document.xpath("//w:body/w:p[w:pPr/w:sectPr]/preceding-sibling::*")
    text = cover.xpath(".//w:t").text
    expect(text).to include("示例标准", "Sample standard", "L 80", "12345")
    expect(text).to include("35.040") unless scope == "enterprise"
    expect_dates(text)
    expect(text).not_to include("点击此处")
  end

  def expect_dates(text)
    expect(text).to match(/2025 *- *06 *- *01发布/)
    expect(text).to match(/2026 *- *01 *- *01实施/)
  end

  def expect_artwork(zip, document)
    ids = document.xpath("//w:body//@r:embed").map(&:value)
    expect(ids).not_to be_empty
    relations = Nokogiri::XML(zip.read("word/_rels/document.xml.rels"))
    ids.each do |id|
      target = relations.at_xpath("//*[@Id='#{id}']/@Target").value
      expect(zip.read("word/#{target}")).not_to be_empty
    end
  end

  def expect_structure(differences)
    message = differences.join("\n")
    expect(differences).to be_empty, message
  end

  {
    "definition list" => ["term:: def\nterm2:: def2", %w[term def term2 def2]],
    "three-level unordered list" => ["* a\n** b\n*** c", %w[a b c]],
  }.each do |kind, (body, texts)|
    it "styles every paragraph in a #{kind}" do
      source = sample("national", "GB", "recommended")
      compile_sample("#{source}\n#{body}\n") do |package, document, _xml|
        expect_document(package, document, "national", "recommended")
        expect(paragraph_texts(document)).to include(*texts)
      end
    end
  end

  def paragraph_texts(document)
    document.xpath("//w:body//w:p").map { |p| p.xpath(".//w:t").text.strip }
  end

  context "with a Roman ordered list and a nested decimal list" do
    let(:source) do
      <<~ADOC
        #{sample('national', 'GB', 'recommended')}

        [lowerroman]
        . first ordered
        .. nested item
        . second ordered

        [upperalpha]
        . lettered item
      ADOC
    end
    let(:items) do
      # The numbered Scope clause heading carries the GB chapter style
      # and template numbering once the clause renderers are registered.
      [["范　围", "affc"], ["first ordered", "ae"], ["nested item", "af6"],
       ["second ordered", "ae"], ["A.lettered item", "affffb"]]
    end

    it "uses the template numbering styles at both levels" do
      compile_sample(source) do |package, document, _xml|
        expect_document(package, document, "national", "recommended")
        expect(ordered_items(document)).to eq(items)
      end
    end
  end

  def ordered_items(document)
    items = document.xpath(
      "//w:body/w:p[w:pPr/w:numPr or w:r/w:t='lettered item']",
    )
    items.map do |paragraph|
      [paragraph.xpath(".//w:t").text,
       paragraph.at_xpath("w:pPr/w:pStyle/@w:val")&.value]
    end
  end

  context "with the national template as a control" do
    let(:path) { template_path("national", "recommended") }
    let(:golden) { Set2025::StructureSummary.new(path) }
    let(:candidate) { Set2025::StructureSummary.new(path) }

    def expect_live_failure(message)
      differences = candidate.differences(golden)
      expect { expect_structure(differences) }
        .to raise_error(RSpec::Expectations::ExpectationNotMetError, message)
    end

    it "passes a matching document without marking it pending" do
      expect_structure(candidate.differences(golden))
    end

    it "fails on a lost section in an otherwise matching document" do
      candidate.sections.shift
      expect_live_failure(/Missing section: 1/)
    end

    it "fails on a lost numbering definition alongside another difference" do
      candidate.sections.shift
      candidate.numbering.delete("abstractNum 0")
      expect_live_failure(/Missing numbering definition: abstractNum 0/)
    end

    it "fails on a lost cover field alongside another difference" do
      candidate.sections.shift
      candidate.cover_fields.delete("ICS")
      expect_live_failure(/Missing cover field: ICS/)
    end
  end

  [
    ["national", "national", "GB", "recommended"],
    ["guidance", "national", "GB", "guidelines"],
    ["local", "local", "DB11", "recommended"],
    ["sector", "sector", "NY", "recommended"],
    ["enterprise", "enterprise", "Q/ABC", "recommended"],
    ["group", "group", "T/ABC", "recommended"],
  ].each do |kind, scope, prefix, mandate|
    it "compiles a #{kind} sample into a styled DOCX package",
       :aggregate_failures do
      expect_sample(scope, prefix, mandate)
    end

    it "styles normative references and terms in a #{kind} DOCX" do
      expect_references_and_terms(scope, prefix, mandate)
    end

    it "matches the #{kind} SET 2025 template structure" do
      path = template_path(scope, mandate)
      # The shipped templates start with the title and scope after the cover.
      source = sample(scope, prefix, mandate, front_matter: false)
      actual = compile_sample(source)
      differences = actual.differences(Set2025::StructureSummary.new(path))
      expect_structure(differences)
    end
  end
end
