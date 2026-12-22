require "spec_helper"
require "metanorma"
require "tmpdir"
require "zip"

RSpec.describe "Compiled drafting explanation cover" do # rubocop:disable RSpec/DescribeClass
  let(:explanation_fields) do
    ["《电力变压器\u00a0第1部分:总则》编制说明", "GB 1094.1", "（征求意见稿）"]
  end
  let(:standard_fields) do
    ["中华人民共和国国家标准", "GB 1094.1", "ICS 29.180", "CCS K41"]
  end

  def source(doctype)
    <<~ADOC
      = Power transformers
      Author
      :doctype: #{doctype}
      :docstage: 30
      :docnumber: 1094
      :partnumber: 1
      :language: zh
      :script: Hans
      :title-main-zh: 电力变压器
      :title-part-zh: 总则
      :title-main-en: Power transformers
      :title-part-en: General
      :library-ics: 29.180
      :library-ccs: K41
      :published-date: 2026-01-01
      :implemented-date: 2026-07-01
      :no-pdf:

      == 工作简况

      编制说明正文。
    ADOC
  end

  def compiled_cover(format, doctype)
    Dir.mktmpdir("gb-explanation-compile") do |dir|
      Dir.chdir(dir) do
        File.write("sample.adoc", source(doctype))
        Metanorma::Compile.new.compile(
          "sample.adoc", type: "gb", extension_keys: [format],
                         agree_to_terms: true
        )
        read_cover("sample.#{format}")
      end
    end
  end

  def read_cover(path)
    Zip::File.open(path) do |zip|
      document = Nokogiri::XML(zip.read("word/document.xml"))
      document.xpath("//w:body/w:p").take_while do |paragraph|
        paragraph.at_xpath("w:pPr/w:sectPr").nil?
      end.map { |paragraph| paragraph.xpath(".//w:t").text }
    end
  end

  %i[doc docx].each do |format|
    it "compiles the explanation title, number and stage into #{format}" do
      cover = compiled_cover(format, "drafting-explanation")
      aggregate_failures do
        expect(cover).to include(*explanation_fields)
        expect(cover.join).not_to match(/中华人民共和国国家标准|ICS|CCS|发布|实施/)
      end
    end

    it "keeps the standard cover in #{format}" do
      cover = compiled_cover(format, "standard")
      aggregate_failures do
        expect(cover).to include(*standard_fields)
        expect(cover.join).not_to include("编制说明")
      end
    end
  end
end
