# frozen_string_literal: true

# Refresh all six goldens explicitly with:
# SET2025_UPDATE_GOLDENS=1 bundle exec rspec spec/set2025/generated_docx_spec.rb
# Normal runs (including CI) compare against the committed goldens.
require "spec_helper"
require "tmpdir"
require "fileutils"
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

  def allowed_styles(scope, mandate)
    template = IsoDoc::Gb::Set2025.template_for(scope, mandate)
    path = File.join(IsoDoc::Gb::Set2025::TEMPLATES_DIR, template.file)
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
    template = IsoDoc::Gb::Set2025.template_for(scope, mandate)
    path = File.join(IsoDoc::Gb::Set2025::TEMPLATES_DIR, template.file)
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

  def sample(scope, prefix, mandate)
    <<~ADOC
      = Sample standard
      :docnumber: 12345
      :copyright-year: 2025
      :language: en
      :script: Latn
      :title-main-en: Sample standard
      :title-main-zh: 示例标准
      :scope: #{scope}
      :prefix: #{prefix}
      :mandate: #{mandate}
      :novalid:
      :no-isobib:

      == Foreword

      Sample foreword.

      == Scope

      Sample #{scope} #{mandate} body.
    ADOC
  end

  def expect_golden(kind)
    golden = File.expand_path("../fixtures/set2025/golden/#{kind}.docx",
                              __dir__)
    if ENV["SET2025_UPDATE_GOLDENS"] == "1"
      FileUtils.mkdir_p(File.dirname(golden))
      FileUtils.cp("sample.docx", golden)
    else
      differences = Set2025::StructureSummary.new("sample.docx")
        .differences(Set2025::StructureSummary.new(golden))
      expect(differences).to be_empty
    end
  end

  def compile_docx(source)
    File.write("sample.adoc", source)
    Metanorma::Compile.new.compile(
      "sample.adoc", type: "gb", extension_keys: %i[xml docx],
                     agree_to_terms: true
    )
  end

  def compile_sample(source, kind)
    Dir.mktmpdir("gb-set2025") do |dir|
      Dir.chdir(dir) do
        compile_docx(source)
        package = Set2025::DocxPackage.new("sample.docx")
        Zip::File.open("sample.docx") do |zip|
          document = Nokogiri::XML(zip.read("word/document.xml")) do |config|
            config.strict.nonet
          end
          yield package, document, Nokogiri::XML(File.read("sample.xml"))
        end
        expect_golden(kind)
      end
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
      compile_sample(sample(scope, prefix, mandate), kind) do |pkg, doc, xml|
        expect_metadata(xml, scope, mandate)
        expect_document(pkg, doc, scope, mandate)
        expect_next_style_chain(scope, mandate)
      end
    end
  end
end
