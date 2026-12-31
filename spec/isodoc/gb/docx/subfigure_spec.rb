# frozen_string_literal: true

require_relative "../../../spec_helper"
require "metanorma/gb/docx"
require "tmpdir"
require "zip"

# A figure holding subfigures (Figure C.2 a/b/c in the rice sample of
# mn-samples-gb), reached through #convert.
RSpec.describe Metanorma::Gb::Docx::Adapter do # rubocop:disable RSpec/SpecFilePathFormat
  let(:image) do
    "data:image/png;base64," \
      "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMC" \
      "AO+aL1sAAAAASUVORK5CYII="
  end
  let(:source) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <bibdata type="standard"><language>zh</language></bibdata>
        <sections>
          <clause id="c1"><fmt-title depth="1">1<tab/>范围</fmt-title>
            <figure id="f2" autonum="2">
              <figure id="f2a" autonum="2 a">
                <fmt-name><span class="fmt-caption-label">a)</span> 糊化前</fmt-name>
                <image src="#{image}"/></figure>
              <figure id="f2b" autonum="2 b">
                <fmt-name><span class="fmt-caption-label">b)</span> 糊化后</fmt-name>
                <image src="#{image}"/></figure>
              <fmt-name><span class="fmt-caption-label">图 2</span> 糊化</fmt-name>
            </figure>
          </clause>
        </sections>
      </metanorma>
    XML
  end
  let(:document) do
    Dir.mktmpdir("gb-subfigure") do |dir|
      path = File.join(dir, "subfigure.docx")
      described_class.new.convert(source, path)
      Zip::File.open(path) do |zip|
        Nokogiri::XML(zip.read("word/document.xml"))
      end
    end
  end

  def text_of(id)
    document.xpath("//w:body/w:p[w:bookmarkStart/@w:name='#{id}']//w:t")
      .map(&:text).join
  end

  it "renders each subfigure caption and the figure caption",
     :aggregate_failures do
    expect(text_of("f2a")).to include("糊化前")
    expect(text_of("f2b")).to include("糊化后")
    expect(text_of("f2")).to include("糊化")
  end

  it "renders every subfigure image" do
    expect(document.xpath("//w:body//w:drawing").size).to eq(2)
  end
end
