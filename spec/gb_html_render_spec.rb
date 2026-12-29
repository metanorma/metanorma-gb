# frozen_string_literal: true

# Self-contained: avoids the gem spec_helper's heavier requires.
require "bundler/setup"
require_relative "../lib/metanorma/gb/document"
require_relative "../lib/metanorma/gb/html"
require "metanorma/html/generator"

# The renderer registration contract: the GB root must dispatch — an
# unregistered root renders reader chrome with no document body. (No
# compiled presentation fixture exists locally; the sample corpus
# carries semantic XML only.)
RSpec.describe "Metanorma::Gb::Html::Renderer" do
  let(:xml) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" \
type="presentation" flavor="gb">
        <bibdata type="standard"><title>GB Test</title></bibdata>
        <sections><clause id="_c1" obligation="normative">
          <title>Scope</title><p id="_p1">The scope.</p>
        </clause></sections>
      </metanorma>
    XML
  end

  let(:page) do
    model = Metanorma::Gb::Document::Root.from_xml(xml)
    Nokogiri::HTML(Metanorma::Html::Generator.generate(model))
  end

  it "renders the GB root to a document body, not an empty shell" do
    model = Metanorma::Gb::Document::Root.from_xml(xml)
    html = Metanorma::Html::Generator.generate(model)
    page = Nokogiri::HTML(html)
    page.css("header, nav, .header-actions, button, kbd").remove

    expect(page.css("p").size).to be >= 1,
                                  "document body rendered no content (root dispatch missing)"
    expect(page.at("body").text).to include("The scope.")
  end

  it "is the renderer the flavor registry resolves" do
    entry = Metanorma::Core::Flavors.find(:gb)
    expect(entry.renderers[:html].call(nil)).to eq(Metanorma::Gb::Html::Renderer)
  end

  context "with a table long enough to span PDF pages" do
    let(:xml) do
      rows = (1..80).map { |i| "<tr><td>Sample #{i}</td></tr>" }
      super().sub("</clause>", <<~XML)
        <table id="samples">
          <fmt-name><span class="fmt-caption-label">Table 1</span> Specimens</fmt-name>
          <thead><tr><th>Sample ID</th></tr></thead>
          <tbody>#{rows.join}</tbody>
        </table>
        </clause>
      XML
    end

    it "omits the continuation caption in HTML", :aggregate_failures do
      expect(page.at("table").text).to include("Sample ID", "Sample 80")
      expect(page.at("body").text).to include("Table 1")
      expect(page.at("body").text).not_to match(/\(continued\)|（续）/)
    end
  end

  ["GB/T 20223—2026", "GB/T 20223"].each do |doc_id|
    context "with document number #{doc_id}" do
      let(:xml) do
        super().sub("</bibdata>",
                    "<docidentifier type='gb'>#{doc_id}</docidentifier>" \
                    "</bibdata>")
      end

      it "carries the same number on the cover and in the print header" do
        numbers = page.css(".gb-print-header, .gb-cover-docid").map(&:text)
        expect(numbers).to eq([doc_id, doc_id])
      end
    end
  end

  it "omits the running header when there is no document number" do
    expect(page.at(".gb-print-header")).to be_nil
  end

  context "with a copyright year" do
    let(:identifier) { "GB/T 20223" }
    let(:xml) do
      super().sub("</bibdata>", <<~XML)
        <docidentifier type="gb">#{identifier}</docidentifier>
        <copyright><from>2026</from></copyright>
        </bibdata>
      XML
    end

    it "appends the year to the draft print header" do
      expect(page.at(".gb-print-header").text).to eq("GB/T 20223—2026")
    end

    it "preserves the draft identifier on the cover" do
      expect(page.at(".gb-cover-docid").text).to eq("GB/T 20223")
    end

    context "with a year already in the identifier" do
      let(:identifier) { "GB/T 20223—2025" }

      it "prints the identifier without appending another year" do
        expect(page.at(".gb-print-header").text).to eq(identifier)
      end
    end
  end

  ["untitled", "inline-header"].each do |marker|
    context "with #{marker} clauses" do
      let(:clauses) do
        (1..5).reverse_each.reduce("") do |child, level|
          number = Array.new(level, "1").join(".")
          <<~XML
            <clause id="untitled-#{level}" #{marker}="true">
              <fmt-title depth="#{level}"><span class="fmt-caption-label">#{number}</span></fmt-title>
              <p id="body-#{level}">Text at level #{level}.</p>
              #{child}
            </clause>
          XML
        end
      end

      let(:xml) do
        super().sub(/<sections>.*<\/sections>/m, <<~XML)
          <sections>
            #{clauses}
            <clause id="titled">
              <title>Requirements</title>
              <fmt-title depth="1">2 Requirements</fmt-title>
              <p>Titled body.</p>
            </clause>
          </sections>
        XML
      end

      (1..5).each do |level|
        context "with level #{level}" do
          let(:paragraph) { page.at("#body-#{level}") }
          let(:number) { Array.new(level, "1").join(".") }

          it "renders no heading" do
            headings = page.at("#untitled-#{level}")
              .css("h1, h2, h3, h4, h5, h6")
            expect(headings).to be_empty
          end

          it "puts the bare number inside the first paragraph" do
            expect(paragraph.at("span.inline-header b").text).to eq(number)
          end

          it "continues with the text on the same line" do
            expect(paragraph.text.strip)
              .to eq("#{number}#{marker == 'inline-header' ? "\u00a0" : " "}Text at level #{level}.")
          end

          it "omits the clause from the TOC" do
            expect(page.css("a[href='#untitled-#{level}']")).to be_empty
          end
        end
      end

      it "keeps the titled sibling's heading" do
        expect(page.at("#titled h1").text).to eq("2 Requirements")
      end

      it "keeps the titled sibling's TOC entry" do
        expect(page.css("a[href='#titled']").map(&:text).join)
          .to include("Requirements")
      end
    end
  end

  context "with the print stylesheet" do
    let(:css) { page.css("style").map(&:text).join("\n") }

    it "hides the header outside print" do
      expect(css).to match(/\.gb-print-header\s*\{\s*display: none;/)
    end

    it "takes the header out of the body flow for print" do
      expect(css).to match(/@media\sprint\s*\{\s*
        \.gb-print-header\s*\{\s*display:\sblock;\s*
        position:\srunning\(gb-document-number\);/x)
    end

    it "repeats the running header in the top page margin" do
      expect(css).to match(/@page\s*\{\s*@top-right\s*\{\s*
        content:\selement\(gb-document-number\);/x)
    end

    it "suppresses the running header on the cover page" do
      expect(css).to match(/@page\s:first\s*\{\s*@top-right\s*\{\s*
        content:\snone;/x)
    end
  end

  context "with a sector (GM/T) standard" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" \
type="presentation" flavor="gb">
          <bibdata type="standard">
            <title>GM Test</title>
            <docidentifier type="gb">GM/T 0002—2012</docidentifier>
            <ext>
              <gbtype>
                <gbscope>sector</gbscope>
                <gbprefix>GM</gbprefix>
                <gbmandate>recommended</gbmandate>
              </gbtype>
            </ext>
          </bibdata>
          <sections><clause id="_c1" obligation="normative">
            <title>范围</title>
            <p id="_p1">范围。</p>
          </clause></sections>
        </metanorma>
      XML
    end

    it "prefixes the header band with the sector standard class" do
      expect(page.at(".header-doc-num").text)
        .to include("中华人民共和国密码行业标准")
    end
  end

  context "with a national standard" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" \
type="presentation" flavor="gb">
          <bibdata type="standard">
            <title>GB Test</title>
            <docidentifier type="gb">GB/T 1.1—2020</docidentifier>
            <ext>
              <gbtype>
                <gbscope>national</gbscope>
                <gbprefix>GB</gbprefix>
                <gbmandate>recommended</gbmandate>
              </gbtype>
            </ext>
          </bibdata>
          <sections><clause id="_c1" obligation="normative">
            <title>范围</title>
            <p id="_p1">范围。</p>
          </clause></sections>
        </metanorma>
      XML
    end

    it "keeps the national standard class in the header band" do
      expect(page.at(".header-doc-num").text)
        .to include("中华人民共和国国家标准")
    end
  end
end
