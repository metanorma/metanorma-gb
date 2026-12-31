# frozen_string_literal: true

require_relative "../../spec_helper"
require_relative "../../../lib/metanorma/gb/presentation/set2025"
require "yaml"
require "zip"

# This spec covers the shared mapping across the packaged template family.
# rubocop:disable-next RSpec/SpecFilePathFormat
RSpec.describe Metanorma::Gb::Presentation::Set2025 do
  # Read at definition time to give each mapping key its own example.
  # rubocop:disable-next RSpec/LeakyLocalVariable
  mapping = YAML.safe_load_file(
    File.expand_path("../../../data/gb/docx/style_mapping.yml", __dir__),
  )

  let(:golden_styles) do
    read_styles(File.expand_path("../../../data/gb/docx/golden.docx", __dir__))
  end

  def read_styles(path)
    Zip::File.open(path) do |zip|
      Nokogiri::XML(zip.read("word/styles.xml")).xpath("//w:style")
        .to_h do |style|
          [style.at_xpath("@w:styleId").value,
           [style.at_xpath("@w:type").value,
            style.at_xpath("w:name/@w:val")&.value]]
        end
    end
  end

  def check_style(styles, id, expected, label)
    expect(styles).to have_key(id), "#{label}: missing style ID #{id}"
    expect(styles.fetch(id)).to eq(expected),
                                "#{label}: style ID #{id} expected " \
                                "#{expected.inspect}, " \
                                "got #{styles.fetch(id).inspect}"
  end

  Metanorma::Gb::Presentation::Set2025::TEMPLATES.each do |template|
    context "with #{template.key} (#{template.file})" do
      let(:styles) do
        read_styles(File.join(Metanorma::Gb::Presentation::Set2025::TEMPLATES_DIR,
                              template.file))
      end
      let(:note_id) { mapping.fetch("paragraph_styles").fetch("note") }
      let(:wrong_id) { mapping.fetch("paragraph_styles").fetch("example") }
      let(:label) { "#{template.file}: paragraph_styles/note" }

      mapping.slice("paragraph_styles",
                    "character_styles").each do |section, ids|
        ids.each do |key, id|
          it "preserves #{section}/#{key} (#{id}) from the national golden" do
            expected = golden_styles.fetch(id)
            expect(expected.first).to eq(section.delete_suffix("_styles"))
            check_style(styles, id, expected,
                        "#{template.file}: #{section}/#{key}")
          end
        end
      end

      it "rejects another existing style ID for paragraph_styles/note" do
        expect do
          check_style(styles, wrong_id, golden_styles.fetch(note_id), label)
        end.to raise_error(RSpec::Expectations::ExpectationNotMetError,
                           /#{Regexp.escape(label)}: style ID .* expected/)
      end
    end
  end
end
