# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/metanorma/gb/docx"
require "tmpdir"
require "base64"
require "zip"

# The card locates this spec alongside the existing DOCX specs.
# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::Docx::Adapter do
  let(:adapter) { described_class.new }

  def sample_source
    File.read(File.expand_path("../../fixtures/docx/sample.adoc", __dir__))
  end

  def sample_image
    Base64.decode64(
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMC" \
      "AO+aL1sAAAAASUVORK5CYII=",
    )
  end

  def compiled_sample(source = sample_source)
    Dir.mktmpdir("gb-docx") do |dir|
      Dir.chdir(dir) do
        File.write("sample.adoc", source)
        File.binwrite("sample.png", sample_image)
        semantic = Asciidoctor.convert_file(
          "sample.adoc", backend: :gb, header_footer: true, to_file: false
        )
        presentation = Metanorma::Gb::Presentation::XMLConvert.new({})
          .convert("sample", semantic, true)
        File.write("sample.presentation.xml", presentation)
        adapter.convert("sample.presentation.xml", "sample.docx")
        read_document("sample.docx")
      end
    end
  end

  def paragraphs(document, xpath = "//w:body/w:p")
    document.xpath(xpath).map do |paragraph|
      [paragraph.xpath(".//w:t").text,
       paragraph.at_xpath("w:pPr/w:pStyle/@w:val")&.value]
    end
  end

  def read_document(path)
    Zip::File.open(path) do |zip|
      Nokogiri::XML(zip.read("word/document.xml"))
    end
  end

  def expected_body
    [
      ["Foreword", "affb"],
      ["Foreword sample paragraph.", "affffb"],
      ["Introduction", "affffffb"],
      ["Introduction sample paragraph.", "affffb"],
      ["Scope", "affc"],
      ["Scope sample paragraph with bold and italic text.", "affffb"],
      ["Requirements", "affc"],
      ["Requirements sample paragraph.", "affffb"],
      ["First sample list item.", "af2"],
      ["Second sample list item.", "af2"],
      ["Measurement", "affd"],
      ["Measurement sample paragraph.", "affffb"],
      ["Table 1\u00a0— Sample measurements", "aff2"],
      ["Figure 1\u3000Sample diagram", "afd"],
      ["Annex sample paragraph.", "affffb"],
      ["Bibliography", "afffff2"],
      ["(informative)Supplementary information", "aff3"],
      ["[1]Example author. Sample reference work. 2025.", "a"],
    ]
  end

  def expected_cells
    ["Quantity", "Result", "Length", "25 mm", "Width", "12 mm"]
      .map { |text| [text, "afffffffff9"] }
  end

  it "renders the compiled GB content with SET 2025 styles",
     :aggregate_failures do
    document = compiled_sample
    expect(paragraphs(document)).to include(*expected_body)
    expect(paragraphs(document, "//w:body/w:tbl//w:tc/w:p"))
      .to eq(expected_cells)
    expect(document.xpath("//w:body//w:drawing").size).to eq(1)
  end

  { "en" => "Sample — GB document", "zh" => "示例 — 国家标准" }
    .each do |language, title|
    context "with a #{language} document" do
      let(:source) do
        text = sample_source.sub(":language: en", ":language: #{language}")
        language == "zh" ? text.sub(":script: Latn", ":script: Hans") : text
      end
      let(:titles) do
        compiled_sample(source)
          .xpath("//w:body/w:p[w:pPr/w:pStyle/@w:val='afffffffff8']")
      end

      it "uses the SET 2025 title style without a colour override",
         :aggregate_failures do
        expect(titles.map { |p| p.xpath(".//w:t").text }).to eq([title])
        expect(titles.xpath(".//w:color")).to be_empty
      end
    end
  end

  describe "GB model parsing" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <bibdata type="standard"><language>en</language></bibdata>
          <preface>
            <foreword id="foreword"><title>Foreword</title><p>Foreword text.</p></foreword>
            <introduction id="intro"><title>Introduction</title><p>Introduction text.</p></introduction>
          </preface>
          <sections><clause id="scope">
            <fmt-title depth="1">1<tab/>Scope</fmt-title>
            <p id="mixed">Before <strong>bold</strong> between <em>italic</em> after.</p>
            <p id="numeric"><fmt-stem><math xmlns="http://www.w3.org/1998/Math/MathML"><mn>25</mn></math></fmt-stem></p>
          </clause></sections>
          <annex id="annex"><title>Annex</title><p>Annex text.</p></annex>
          <bibliography><references id="refs" normative="false"><title>Bibliography</title></references></bibliography>
          <indexsect id="index"><title>Index</title><p>Index text.</p></indexsect>
        </metanorma>
      XML
    end
    let(:model) { adapter.send(:parse_xml, xml) }

    def zone_ids(model)
      [model.preface.foreword, model.preface.introduction,
       model.sections.clause, model.annex,
       model.bibliography.references, model.indexsect]
        .map { |zone| Array(zone).map(&:id) }
    end

    def converted_model(model)
      Dir.mktmpdir("gb-docx-order") do |dir|
        path = File.join(dir, "ordered.docx")
        adapter.convert_model(model, path)
        read_document(path)
      end
    end

    it "uses the GB root instead of the ISO root" do
      expect(model).to be_a(Metanorma::Gb::Document::Root)
    end

    it "carries every GB document zone on the GB root" do
      ids = %w[foreword intro scope annex refs index].zip
      expect(zone_ids(model)).to eq(ids)
    end

    it "preserves inline ordering, numeric stems and index content" do
      expect(paragraphs(converted_model(model))).to include(
        ["Before bold between italic after.", "affffb"], ["25", "affffb"],
        ["Index", "afffffffffff3"], ["Index text.", "affffb"]
      )
    end
  end
end
