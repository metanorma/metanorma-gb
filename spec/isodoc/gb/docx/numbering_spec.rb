# frozen_string_literal: true

require_relative "../../../../lib/metanorma/gb/docx"

RSpec.describe Metanorma::Gb::Docx::Numbering do # rubocop:disable RSpec/SpecFilePathFormat
  let(:resolver) { described_class.new }

  cases = {
    "chapter" => [["affc", "1", "%1%2　", "decimal"]],
    "intro" => [["a6", "0", "%1", "none"]],
    "annex" => [["aff3", "0", "附录%1", "upperLetter"]],
    "annex-en" => [["af0", "0", "附 录(Annex) %1", "upperLetter"]],
    "note" => [["a5", "0", "注%1：", "decimal"]],
    "example" => [["afa", "0", "示例%1：", "decimal"]],
    "figure-table-footnote" => [["af4", "0", "%1", "lowerLetter"]],
    "dash" => [["af2", "0", "%1——", "none"], ["2", "1", "\uF0B7", "none"],
               ["af3", "2", "\uF075", "bullet"]],
    "decimal" => [["aff9", "0", "%1)", "decimal"]],
    "alpha" => [["af5", "0", "%1)", "lowerLetter"],
                ["af6", "1", "%2)", "decimal"],
                ["af7", "2", "(%3)", "decimal"]],
    "roman-upper" => [["aff1", "0", "%1)", "upperRoman"]],
    "roman-lower" => [["ae", "0", "%1)", "lowerRoman"]],
    "boxed" => [["ad", "0", "[%1]", "decimal"]],
    "bullet" => [["21", "0", "\uF075", "bullet"]],
  }
  %w[affd affe afff afff0 afff1].each_with_index do |id, index|
    ilvl = index + 2
    text = "%1%2#{(3..(ilvl + 1)).map { |n| ".%#{n}" }.join}　"
    cases["clause-#{index + 1}"] = [[id, ilvl.to_s, text, "decimal"]]
    cases["untitled-#{index}"] = [["a#{index}", ilvl.to_s, text, "decimal"]]
  end

  data = File.expand_path("../../../../data/gb", __dir__)
  numbering = YAML.safe_load_file(File.join(data,
                                            "numbering.yml")).fetch("templates")

  numbering.each do |template|
    context "with the #{template.fetch('key')} template" do
      let(:resolver) { described_class.new(template: template.fetch("key")) }
      let(:styles_by_id) do
        path = File.expand_path("../../../../data/gb/style_inventory.yml",
                                __dir__)
        styles = YAML.safe_load_file(path).fetch("templates")
        styles.find { |entry| entry.fetch("key") == template.fetch("key") }
          .fetch("styles")
          .to_h { |style| [style.fetch("id"), style] }
      end

      cases.each do |family, levels|
        levels.each_with_index do |(id, ilvl, text, format), level|
          context "with #{family} at family level #{level}" do
            let(:result) { resolver.resolve(family, level: level) }
            let(:num) do
              template.fetch("nums").find do |entry|
                entry.fetch("id") == result[:num_id]
              end
            end
            let(:definition) do
              template.fetch("abstract_nums").find do |entry|
                entry.fetch("id") == num.fetch("abstract_num_id")
              end
            end

            it "resolves the style and numbering format" do
              expect(result).to include(
                style_id: id, style_name: styles_by_id.fetch(id).fetch("name"),
                ilvl: ilvl, text: text, format: format
              )
            end

            it "resolves the abstract numbering ID" do
              expect(result[:abstract_num_id]).to eq(definition.fetch("id"))
            end

            it "uses a level bound to the style" do
              expect(definition.fetch("levels")).to include(
                a_hash_including("ilvl" => ilvl, "text" => text,
                                 "format" => format, "p_style" => id),
              )
            end
          end
        end
      end
    end
  end

  it "keeps later lookups intact when a caller edits the marker text" do
    resolver.resolve("dash").fetch(:text) << "MUT"

    expect(resolver.resolve("dash")).to include(text: "%1——")
  end

  it "defaults to the first family level" do
    expect(resolver.resolve("clause-1")).to include(ilvl: "2")
  end

  it "rejects a second level on a depth key" do
    expect { resolver.resolve("clause-1", level: 1) }
      .to raise_error(ArgumentError,
                      /clause-1.*beyond what the template defines/)
  end

  it "rejects the level after the last bound dash level" do
    expect { resolver.resolve("dash", level: 3) }
      .to raise_error(ArgumentError, /dash.*beyond what the template defines/)
  end

  it "rejects unknown families" do
    expect { resolver.resolve("missing") }
      .to raise_error(ArgumentError,
                      /Unknown SET 2025 numbering family "missing"/)
  end
end
