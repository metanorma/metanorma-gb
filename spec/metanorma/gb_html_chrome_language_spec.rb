# frozen_string_literal: true

require "bundler/setup"
require_relative "../../lib/metanorma/gb/document"
require_relative "../../lib/metanorma/gb/html"
require "metanorma/html/generator"
require "moxml"

# The reader-chrome labels are taken from the GB i18n table for the
# document's own language, read from the document model's bibdata.
RSpec.describe "GB reader chrome language" do
  def toc_heading(language)
    xml = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <bibdata type="standard"><title>GB Test</title><language>#{language}</language></bibdata>
        <sections><clause id="_c1" obligation="normative">
          <title>Scope</title><p id="_p1">The scope.</p>
        </clause></sections>
      </metanorma>
    XML
    model = Metanorma::Gb::Document::Root.from_xml(xml)
    doc = Moxml.new.parse_html(Metanorma::Html::Generator.generate(model))
    doc.at_css(".toc-heading").text
  end

  it "uses the zh-Hans chrome labels for a zh document" do
    expect(toc_heading("zh")).to eq "目录"
  end

  it "uses the English chrome labels for an en document" do
    expect(toc_heading("en")).to eq "Contents"
  end
end
