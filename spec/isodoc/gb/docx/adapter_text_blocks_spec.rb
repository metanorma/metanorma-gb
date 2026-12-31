# frozen_string_literal: true

require_relative "../../../spec_helper"
require "metanorma/gb/docx"
require "tmpdir"
require "zip"

# The GB heading, term, list and index renderers, reached through #convert.
RSpec.describe Metanorma::Gb::Docx::Adapter do # rubocop:disable RSpec/SpecFilePathFormat
  let(:source) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <bibdata type="standard"><language>zh</language></bibdata>
        <sections>
          #{heading('c1', '1', '范围')}
            #{heading('c11', '1.1', '一级条')}
              #{heading('c111', '1.1.1', '二级条')}
                <ol id="ol1" type="arabic">
                  <li id="ol1a"><p>数字项</p>
                    <ul id="ul1"><li id="ul1a"><p>嵌套项</p></li></ul>
                  </li>
                </ol>
              </clause>
            </clause>
          </clause>
          <terms id="t" obligation="normative">
            <fmt-title depth="1"><span class="fmt-caption-label"><semx element="autonum">2</semx></span><span class="fmt-caption-delim"><tab/></span><semx element="title">术语和定义</semx></fmt-title>
            <term id="t1"><fmt-name>2.1</fmt-name>
              <fmt-termsource>［来源：GB/T 1］</fmt-termsource></term>
            <term id="t2"><fmt-name>2.1.1</fmt-name></term>
          </terms>
        </sections>
        <indexsect id="idx"><fmt-title>索引</fmt-title>
          <ul><li>apple<ul><li>zest</li></ul></li><li>Eagle</li></ul>
        </indexsect>
      </metanorma>
    XML
  end
  let(:package) do
    Dir.mktmpdir("gb-text-blocks") do |dir|
      path = File.join(dir, "text_blocks.docx")
      described_class.new.convert(source, path)
      Zip::File.open(path) do |zip|
        %w[document styles].to_h do |part|
          [part, Nokogiri::XML(zip.read("word/#{part}.xml"))]
        end
      end
    end
  end
  let(:constructs) do
    YAML.safe_load_file(
      File.expand_path("../../../../data/gb/style_mapping.yml", __dir__),
    ).fetch("constructs")
  end

  def heading(id, number, title)
    <<~XML
      <clause id="#{id}">
        <fmt-title depth="#{number.count('.') + 1}"><span class="fmt-caption-label"><semx element="autonum">#{number}</semx></span><span class="fmt-caption-delim"><tab/></span><semx element="title">#{title}</semx></fmt-title>
    XML
  end

  # The construct key the canonical map gives the saved style id. Several
  # template generations may share a key (一级项 and 一级项2), so the
  # rendered style is read back to its key instead of picking one name.
  def construct(style_id)
    name = package.fetch("styles")
      .at_xpath("//w:style[@w:styleId='#{style_id}']/w:name/@w:val")&.value
    constructs[name]
  end

  def paragraph(text)
    package.fetch("document")
      .at_xpath("//w:body/w:p[normalize-space(.) = '#{text}']") ||
      raise("No paragraph #{text}")
  end

  def property(text, path)
    paragraph(text).at_xpath("w:pPr/#{path}/@w:val")&.value
  end

  def p_style(text)
    construct(property(text, "w:pStyle"))
  end

  def numbering(text)
    %w[w:numPr/w:numId w:numPr/w:ilvl].map { |path| property(text, path) }
  end

  it "styles headings at levels 1 to 3 by depth" do
    expect(%w[范围 一级条 二级条].map { |text| p_style(text) })
      .to eq(%w[clause/title[1] clause/title[2] clause/title[3]])
  end

  it "styles each term by depth and its source", :aggregate_failures do
    expect([p_style("2.1"), p_style("2.1.1")]).to eq(%w[term[1] term[2]])
    source = paragraph("［来源：GB/T 1］").at_xpath(".//w:rStyle/@w:val").value
    expect(construct(source)).to eq("term/termsource")
  end

  it "styles and numbers the outer ordered list item", :aggregate_failures do
    expect(p_style("数字项")).to eq("ol/li[decimal]")
    num_id, ilvl = numbering("数字项")
    expect([num_id, ilvl]).to match([/\A[1-9]\d*\z/, "0"])
  end

  it "styles and numbers the nested unordered list item", :aggregate_failures do
    expect(p_style("嵌套项")).to eq("ul/li[unmarked][level=2]")
    num_id, ilvl = numbering("嵌套项")
    expect([num_id, ilvl]).to match([/\A[1-9]\d*\z/, "1"])
    expect(num_id).not_to eq(numbering("数字项").first)
  end

  it "renders the index title, letters and entries with the GB styles" do
    keys = %w[title letter index index letter index]
    expect(%w[索引 A apple zest E Eagle].map { |text| p_style(text) })
      .to eq(keys.map { |key| "indexsect/#{key}" })
  end
end
