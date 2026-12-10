# frozen_string_literal: true

require_relative "../../../spec_helper"
require "tmpdir"
require "metanorma/iso/document"
require "uniword"
require "isodoc/iso/docx"

# The GB card keeps this spec under the GB renderer path.
RSpec.describe IsoDoc::Iso::Docx::Renderers::BibliographyRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  def presentation_xml
    <<~XML
      <iso-standard xmlns="https://www.metanorma.org/ns/iso">
        <bibliography>
          <references>
            <bibitem id="first">
              <biblio-tag>[1] </biblio-tag>
              <formattedref>First source.</formattedref>
            </bibitem>
            <bibitem id="second">
              <biblio-tag>[2] </biblio-tag>
              <formattedref>Second source.</formattedref>
            </bibitem>
          </references>
        </bibliography>
      </iso-standard>
    XML
  end

  def rendered_entries
    Dir.mktmpdir do |dir|
      path = File.join(dir, "bibliography.docx")
      IsoDoc::Iso::Docx::Adapter.new.convert(presentation_xml, path)
      Zip::File.open(path) do |zip|
        doc = Nokogiri::XML(zip.read("word/document.xml"))
        ns = { "w" => "http://schemas.openxmlformats.org/wordprocessingml/2006/main" }
        entries = doc.xpath("//w:p[w:pPr/w:pStyle[@w:val='BiblioEntry']]", ns)
        entries.map { |p| p.xpath(".//w:t", ns).map(&:text).join }
      end
    end
  end

  it "preserves the presentation labels on successive bibliography entries" do
    expect(rendered_entries).to eq(["[1] First source.", "[2] Second source."])
  end
end
