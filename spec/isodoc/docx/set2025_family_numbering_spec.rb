# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/isodoc/gb/docx"
require "tmpdir"
require "zip"

# Exercise the adapter's mapping against each shipped template's actual XML.
# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe IsoDoc::Gb::Docx::Adapter do
  # rubocop:disable-next RSpec/LeakyLocalVariable
  mapping = YAML.safe_load_file(described_class::STYLE_MAPPING_CONFIG)

  def read_numbering(path)
    Zip::File.open(path) do |zip|
      Nokogiri::XML(zip.read("word/numbering.xml"))
    end
  end

  def definition_id(numbering, id)
    num = numbering.at_xpath("//w:num[@w:numId='#{id}']")
    expect(num).not_to be_nil, "Missing numId #{id}"
    num.at_xpath("w:abstractNumId/@w:val").value
  end

  def abstract_numbering(numbering, id)
    abstract_id = definition_id(numbering, id)
    abstract = numbering.at_xpath(
      "//w:abstractNum[@w:abstractNumId='#{abstract_id}']",
    )
    expect(abstract).not_to be_nil, "Missing abstractNum #{abstract_id}"
    abstract
  end

  def level_signatures(numbering, id)
    levels = abstract_numbering(numbering, id).xpath("w:lvl")
    expect(levels).not_to be_empty
    levels.to_h do |level|
      [level.at_xpath("@w:ilvl").value,
       [level.at_xpath("w:numFmt/@w:val").value,
        level.at_xpath("w:lvlText/@w:val").value]]
    end
  end

  def list_keys
    { "Dash item." => "level_item_list", "Decimal item." => "decimal_list" }
  end
  let(:golden_numbering) do
    read_numbering(File.expand_path("../../../data/gb/docx/golden.docx",
                                    __dir__))
  end
  let(:source) do
    <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
        <bibdata type="standard"><language>en</language></bibdata>
        <sections><clause id="scope"><fmt-title depth="1">1<tab/>Scope</fmt-title>
          <ul id="dash"><li><p>Dash item.</p></li></ul>
          <ol id="decimal" type="arabic"><li><p>Decimal item.</p></li></ol>
        </clause></sections>
      </metanorma>
    XML
  end

  def paragraph_num_id(document, text)
    document.at_xpath(
      "//w:p[.//w:t='#{text}']/w:pPr/w:numPr/w:numId/@w:val",
    ).value
  end

  def expect_list_instance(output, id, key)
    template_id = adapter.resolver.numbering_id(key)
    return expect(id.to_i).to eq(template_id) if key == "level_item_list"

    expect_restarted_list(output, id, template_id)
  end

  def expect_restarted_list(output, id, template_id)
    expect(id.to_i).not_to eq(template_id)
    expect(definition_id(output, id))
      .to eq(definition_id(numbering, template_id))
  end

  def expect_list_numbering(parts, text, key, national_id)
    document, output_numbering = parts
    id = paragraph_num_id(document, text)
    expect_list_instance(output_numbering, id, key)
    expect(level_signatures(output_numbering, id))
      .to eq(level_signatures(golden_numbering, national_id))
  end

  def generated_parts(adapter)
    Dir.mktmpdir("gb-family-numbering") do |dir|
      path = File.join(dir, "sample.docx")
      adapter.convert(source, path)
      Zip::File.open(path) do |zip|
        %w[document numbering].map do |part|
          Nokogiri::XML(zip.read("word/#{part}.xml"))
        end
      end
    end
  end

  IsoDoc::Gb::Set2025::TEMPLATES.each do |template|
    context "with #{template.key} (#{template.file})" do
      let(:path) do
        File.join(IsoDoc::Gb::Set2025::TEMPLATES_DIR, template.file)
      end
      let(:adapter) { described_class.new(template_path: path) }
      let(:numbering) { read_numbering(path) }

      mapping.fetch("numbering").each do |key, national_id|
        it "resolves #{key} to the national golden's level formats and texts" do
          actual_id = adapter.resolver.numbering_id(key)
          expect(level_signatures(numbering, actual_id))
            .to eq(level_signatures(golden_numbering, national_id))
        end
      end

      it "follows inherited numbering for a first-level clause heading" do
        ids = IsoDoc::Gb::Docx::Numbering.template_ids(path, "clause" => "affd")
        expect(ids).to eq(clause: adapter.resolver.numbering_id(:body_clause))
      end

      it "uses the template's dash and decimal definitions in the DOCX" do
        parts = generated_parts(adapter)
        list_keys.each do |text, key|
          expect_list_numbering(parts, text, key,
                                mapping.fetch("numbering")[key])
        end
      end
    end
  end
end
