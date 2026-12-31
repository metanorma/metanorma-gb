# frozen_string_literal: true

require_relative "../../../spec_helper"
require "metanorma/gb/docx/adapter"
require "tmpdir"
require "zip"

# Cover lines of a draft that partly replaces an earlier standard, cut
# down from the bibdata of the rice sample in mn-samples-gb (GB/T 80021.1,
# stage 30, partly replacing GB/T 88021-2016).
RSpec.describe Metanorma::Gb::Docx::CoverRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  let(:locality) do
    "<localityStack><locality type=\"clause\">" \
      "<referenceFrom>7</referenceFrom></locality></localityStack>"
  end

  def bibdata(language: "zh", stage: "30", relation_extra: "")
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <bibdata type="standard">
          <docidentifier type="gb">GB/T 80021.1</docidentifier>
          <date type="published"><on>2018-08-10</on></date>
          <date type="updated"><on>2018-08-08</on></date>
          <language current="true">#{language}</language>
          <status><stage>#{stage}</stage></status>
          <relation type="obsoletes"><bibitem>
            <docidentifier>GB/T 88021-2016</docidentifier>
          </bibitem>#{relation_extra}</relation>
        </bibdata>
      </metanorma>
    XML
    Metanorma::Gb::Docx::Adapter.new.send(:parse_xml, xml).bibdata
  end

  def empty_document
    document = Uniword::Builder::DocumentBuilder.new(
      Uniword.load(Metanorma::Gb::Docx::Templates.template_path),
    )
    document.model.body.paragraphs.clear
    document.model.body.element_order = []
    document
  end

  def cover_texts(bib)
    document = empty_document
    described_class.new.render(bib, document)
    Dir.mktmpdir("gb-cover-draft") do |dir|
      path = File.join(dir, "cover.docx")
      Uniword::DocumentWriter.new(document.model).save(path)
      paragraph_texts(path)
    end
  end

  def paragraph_texts(path)
    Zip::File.open(path) do |zip|
      Nokogiri::XML(zip.read("word/document.xml"))
        .xpath("//w:body/w:p").map { |p| p.xpath(".//w:t").text }
    end
  end

  it "labels a replacement cited with a locality as partial" do
    expect(cover_texts(bibdata(relation_extra: locality)))
      .to include("部分代替 GB/T 88021-2016")
  end

  it "keeps the plain label for a whole replacement" do
    expect(cover_texts(bibdata)).to include("代替 GB/T 88021-2016")
  end

  it "labels a partial replacement in English" do
    expect(cover_texts(bibdata(language: "en", relation_extra: locality)))
      .to include("Partly Supercedes GB/T 88021-2016")
  end

  it "prints the manuscript completion date of a draft" do
    expect(cover_texts(bibdata)).to include("（本稿完成日期：2018-08-08）")
  end

  it "prints the completion date in English" do
    expect(cover_texts(bibdata(language: "en")))
      .to include("(Completion date for this manuscript: 2018-08-08)")
  end

  it "omits the completion date once published" do
    expect(cover_texts(bibdata(stage: "60")).join)
      .not_to include("本稿完成日期")
  end
end
