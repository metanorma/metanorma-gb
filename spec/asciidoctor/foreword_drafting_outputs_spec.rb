require "spec_helper"
require "tmpdir"
require "zip"
require "uniword"
require_relative "../../lib/metanorma/gb/docx"
require_relative "../../lib/metanorma/gb/document"
require_relative "../../lib/metanorma/gb/html"
require "metanorma/html/generator"

# The foreword lines come from the contributor attributes. They must reach
# every output the semantic XML feeds, not only the semantic XML itself.
# rubocop:disable RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::Converter do
  # rubocop:enable RSpec/SpecFilePathFormat
  def sentences
    [
      "本文件由测试提出单位提出。",
      "本文件由测试归口单位归口。",
      "本文件起草单位：甲单位、乙单位。",
      "本文件主要起草人：张三、李四。",
    ]
  end

  def semantic
    Asciidoctor.convert(<<~ADOC, backend: :gb, header_footer: true)
      = Document title
      :language: zh
      :docfile: test.adoc
      :docnumber: 123
      :nodoc:
      :novalid:
      :proposer: 测试提出单位
      :authority: 测试归口单位
      :author-committee: 甲单位
      :author-committee_2: 乙单位
      :author: 张三, 李四

      == Scope

      Scope text.
    ADOC
  end

  def presentation
    Metanorma::Gb::Presentation::XMLConvert.new({}).convert("test", semantic, true)
  end

  # The credit lines only count inside the foreword, so each output is
  # narrowed to the foreword the semantic XML put them in.
  def foreword_id
    Nokogiri::XML(presentation).remove_namespaces!
      .at_xpath("//preface/foreword")["id"]
  end

  def credit_lines(nodes)
    nodes.map { |node| node.text.strip }
      .select { |text| text.start_with?("本文件") }
  end

  # The foreword's heading and the body paragraphs that follow it.
  def docx_body(presentation_xml)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "test.docx")
      Metanorma::Gb::Docx::Adapter.new.convert(presentation_xml, path)
      docx = Zip::File.open(path) { |zip| zip.read("word/document.xml") }
      Nokogiri::XML(docx).remove_namespaces!
    end
  end

  def docx_foreword_paragraphs(presentation_xml)
    heading = docx_body(presentation_xml)
      .at_xpath("//body/p[bookmarkStart/@name='#{foreword_id}']")
    style = heading.at_xpath("following-sibling::p/pPr/pStyle/@val").value
    heading.xpath("following-sibling::p").take_while do |p|
      p.at_xpath("pPr/pStyle/@val")&.value == style
    end
  end

  def fo_ns
    { "fo" => "http://www.w3.org/1999/XSL/Format" }
  end

  def keep_renderer_fo
    allow(Mn2pdf).to receive(:convert).and_wrap_original do |convert, *args|
      args.last["--debug"] = ""
      convert.call(*args)
    end
  end

  # The FO the PDF renderer was given, independently of PDF font encoding,
  # narrowed to the preface pages that hold the foreword.
  def pdf_blocks(presentation_xml)
    keep_renderer_fo
    Dir.mktmpdir do |dir|
      output = File.join(dir, "test.pdf")
      Metanorma::Gb::PdfConvert.new({}).convert("test", presentation_xml, false,
                                             output)
      Nokogiri::XML(File.read("#{output}.fo.xml"))
        .xpath("//fo:page-sequence[@master-reference='preface']//fo:block",
               fo_ns)
    end
  end

  it "keeps the lines in the presentation XML" do
    xml = Nokogiri::XML(presentation).remove_namespaces!
    expect(credit_lines(xml.xpath("//preface/foreword//p"))).to eq(sentences)
  end

  it "prints the lines in the DOCX output" do
    expect(credit_lines(docx_foreword_paragraphs(presentation)))
      .to eq(sentences)
  end

  it "prints the lines in the PDF output" do
    expect(credit_lines(pdf_blocks(presentation))).to eq(sentences)
  end

  it "prints the lines in the HTML output" do
    html = Metanorma::Html::Generator.generate(
      Metanorma::Gb::Document::Root.from_xml(presentation),
    )
    foreword = Nokogiri::HTML(html).at_css("div[id='#{foreword_id}']")
    expect(credit_lines(foreword.css("p"))).to eq(sentences)
  end
end
