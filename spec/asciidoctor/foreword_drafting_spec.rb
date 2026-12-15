require "spec_helper"

# The card specifies this integration spec's path.
# rubocop:disable RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::Converter do
  # rubocop:enable RSpec/SpecFilePathFormat
  let(:credits) do
    {
      proposer: ":proposer: A & B",
      authority: ":authority: C",
      organizations: ":author-committee: D\n:author-committee_2: E",
      people: ":author: Zhang Wei, Li Ming",
    }
  end
  let(:zh_sentences) do
    [
      "本文件由A & B提出。",
      "本文件由C归口。",
      "本文件起草单位：D、E。",
      "本文件主要起草人：Zhang Wei、Li Ming。",
    ]
  end

  let(:en_paragraphs) do
    [[
      "Existing text.",
      "This document was proposed by A & B.",
      "This document is under the jurisdiction of C.",
      "Drafting organizations of this document: D, E.",
      "Main drafters of this document: Zhang Wei, Li Ming.",
    ]]
  end

  def convert_foreword(credits, language: "zh", preface: "", options: "")
    input = <<~ADOC
      = Document title
      :language: #{language}
      :docfile: test.adoc
      :docnumber: 123
      :nodoc:
      :novalid:
      #{([options] + credits.values).reject(&:empty?).join("\n")}

      #{preface}

      == Scope

      Scope text.
    ADOC
    output = Asciidoctor.convert(input, backend: :gb, header_footer: true)
    Nokogiri::XML(output).remove_namespaces!
  end

  it "creates a Chinese foreword when there is no preface" do
    xml = convert_foreword(credits)
    forewords = xml.xpath("/*/preface/foreword")
    expect(forewords.map { |node| node.elements.map(&:text) })
      .to eq([["前言", *zh_sentences]])
  end

  it "appends English credits to the existing foreword" do
    preface = "== Foreword\n\nExisting text."
    xml = convert_foreword(credits, language: "en", preface: preface)
    forewords = xml.xpath("/*/preface/foreword")
    expect(forewords.map { |node| node.xpath("p").map(&:text) })
      .to eq(en_paragraphs)
  end

  %i[proposer authority organizations people].each_with_index do |role, index|
    it "omits the sentence without #{role}" do
      xml = convert_foreword(credits.reject { |key, _| key == role })
      expected = zh_sentences.dup
      expected.delete_at(index)
      expect(xml.xpath("/*/preface/foreword/p").map(&:text)).to eq(expected)
    end
  end

  it "places the generated foreword before an introduction" do
    xml = convert_foreword(credits, preface: "== 引言\n\nIntroduction text.")
    expect(xml.xpath("/*/preface/*").map(&:name))
      .to eq(%w[foreword introduction])
  end

  it "does not create a foreword without drafting contributors" do
    expect(convert_foreword({}).xpath("//foreword")).to be_empty
  end

  it "does not create a foreword for a drafting explanation with a proposer" do
    xml = convert_foreword({ proposer: ":proposer: 中国电器工业协会" },
                           options: ":doctype: drafting-explanation")
    expect(xml.xpath("//foreword")).to be_empty
  end

  it "keeps an authored drafting explanation foreword without adding credits" do
    xml = convert_foreword(credits, options: ":doctype: drafting-explanation",
                                    preface: "== 前言\n\nAuthored text.")
    expect(xml.xpath("/*/preface/foreword/p").map(&:text))
      .to eq(["Authored text."])
  end

  it "creates a foreword with only the author byline as a drafter" do
    output = Asciidoctor.convert(ASCIIDOC_BLANK_HDR, backend: :gb,
                                                     header_footer: true)
    xml = Nokogiri::XML(output).remove_namespaces!
    expect(xml.xpath("/*/preface/foreword/*").map(&:text))
      .to eq(["Foreword", "Main drafters of this document: Author."])
  end

  it "keeps the foreword title and lines in sectioned semantic mode" do
    xml = convert_foreword(credits, options: ":sectioned-semantic:")
    forewords = xml.xpath("/*/preface/foreword")
    expect(forewords.map { |node| node.elements.map(&:text) })
      .to eq([["前言", *zh_sentences]])
  end

  it "does not repeat a credit the foreword already states" do
    preface = "== 前言\n\n#{zh_sentences.first}"
    xml = convert_foreword(credits, preface: preface)
    expect(xml.xpath("/*/preface/foreword/p").map(&:text)).to eq(zh_sentences)
  end

  it "names an organisation once when it is listed twice" do
    repeated = { organizations: ":author-committee: D\n:author-committee_2: D" }
    xml = convert_foreword(repeated)
    expect(xml.xpath("/*/preface/foreword/p").map(&:text))
      .to eq(["本文件起草单位：D。"])
  end

  it "does not create a foreword for contributors with blank names" do
    blank = { people: ":author: \u3000, \u00A0" }
    expect(convert_foreword(blank).xpath("//foreword")).to be_empty
  end

  it "respects keep-boilerplate even when contributors are present" do
    xml = convert_foreword(credits, options: ":keep-boilerplate:")
    expect(xml.xpath("//foreword")).to be_empty
  end
end
