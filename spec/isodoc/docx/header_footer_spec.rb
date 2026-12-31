# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/metanorma/gb/docx/header_footer"
require "tmpdir"

# The card specifies this path for the DOCX fixture spec.
RSpec.describe Metanorma::Gb::Docx::HeaderFooter do # rubocop:disable RSpec/SpecFilePathFormat
  let(:parts) { described_class.new("national") }
  let(:namespaces) { Set2025::DocxSections::NAMESPACES }
  let(:rels_namespace) { Set2025::DocxSections::REL_NAMESPACE }
  let(:document) do
    Nokogiri::XML(<<~XML)
      <w:document xmlns:w="#{namespaces.fetch('w')}" xmlns:r="#{rels_namespace}">
        <w:body>
          <w:p><w:r><w:t>GB/T 20223—2026</w:t></w:r></w:p>
          <w:p><w:r><w:t>Scope</w:t></w:r></w:p>
        </w:body>
      </w:document>
    XML
  end

  def sections_with_parts
    body = document.at_xpath("//w:body", namespaces)
    manager = Metanorma::Gb::Docx::SectionManager.new("national")
    manager.apply(body, body.element_children.first)
    body.xpath(".//w:sectPr", namespaces).zip([parts.cover, parts.body])
  end

  def entries
    files = {}
    pkg_ns = "http://schemas.openxmlformats.org/package/2006/relationships"
    relationships = Nokogiri::XML::Builder.new do |xml|
      xml.Relationships("xmlns" => pkg_ns) do
        sections_with_parts.each do |section, group|
          add_fixture_parts(group, section, xml, files)
        end
      end
    end
    files.merge("word/document.xml" => document.to_xml,
                "word/_rels/document.xml.rels" => relationships.to_xml)
  end

  def add_fixture_parts(group, section, xml, files)
    group.each do |kind, refs|
      refs.each do |type, part|
        id = "rId#{files.size + 1}"
        files[part.name] = part.xml
        xml.Relationship("Id" => id, "Type" => part.relationship_type,
                         "Target" => part.name.delete_prefix("word/"))
        add_reference(section, kind, type, id)
      end
    end
  end

  def add_reference(section, kind, type, id)
    ref = Nokogiri::XML::Node.new("#{kind}Reference", document)
    ref.namespace = section.namespace
    ref["w:type"] = type
    ref["r:id"] = id
    first_property = section.at_xpath("w:type | w:pgSz", namespaces)
    first_property.add_previous_sibling(ref)
  end

  def read_sections
    Dir.mktmpdir do |dir|
      path = File.join(dir, "sample.docx")
      Zip::OutputStream.open(path) do |zip|
        entries.each do |name, content|
          zip.put_next_entry(name)
          zip.write(content)
        end
      end
      Set2025::DocxSections.new(path).sections
    end
  end

  %i[headers footers].each do |kind|
    it "keeps all three cover #{kind} blank", :aggregate_failures do
      group = read_sections.first.public_send(kind)
      expect(group.keys).to contain_exactly("first", "default", "even")
      expect(group.values.flat_map(&:fields)).to be_empty
      expect(group.values.map { |part| part.xml.text.strip }.uniq).to eq([""])
    end
  end

  { "default" => %w[afffff0 affff8], "even" => %w[afffff1 affff7] }
    .each do |type, (header_style, footer_style)|
    it "uses the running head field and style for #{type} body pages",
       :aggregate_failures do
      header = read_sections.last.headers.fetch(type)
      expect(header.fields)
        .to eq(['STYLEREF 标准文件_文件编号 \* MERGEFORMAT'])
      expect(paragraph_style(header)).to eq(header_style)
    end

    it "uses the page field and style for #{type} body pages",
       :aggregate_failures do
      footer = read_sections.last.footers.fetch(type)
      expect(footer.fields).to eq(['PAGE \* MERGEFORMAT'])
      expect(paragraph_style(footer)).to eq(footer_style)
    end
  end

  def paragraph_style(part)
    part.xml.at_xpath("//w:pStyle/@w:val", namespaces).value
  end

  %w[header footer].zip(%w[hdr ftr]).each do |kind, root|
    it "supplies package metadata for each #{kind}", :aggregate_failures do
      group = [parts.cover, parts.body].flat_map { |s| s.fetch(kind).values }
      expect(group.map(&:name).uniq.size).to eq(5)
      expect(group.map(&:relationship_type).uniq).to eq([rel_type(kind)])
      expect(group.map(&:content_type).uniq).to eq([content_type(kind)])
      expect(group.map { |part| part_root(part) }.uniq).to eq([root])
    end
  end

  def rel_type(kind)
    "#{rels_namespace}/#{kind}"
  end

  def part_root(part)
    Nokogiri::XML(part.xml).root.name
  end

  def content_type(kind)
    "application/vnd.openxmlformats-officedocument.wordprocessingml.#{kind}+xml"
  end
end
