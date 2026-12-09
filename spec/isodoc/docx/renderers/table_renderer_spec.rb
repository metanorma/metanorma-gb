# frozen_string_literal: true

require_relative "../../../spec_helper"
require "metanorma/iso"
require "uniword"
require "isodoc/gb/docx/renderers/table_renderer"

# The card fixes this path under spec/isodoc/docx/renderers.
RSpec.describe IsoDoc::Gb::Docx::Renderers::TableRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  let(:table) do
    row = Struct.new(:th, :td).new([], [])
    section = Struct.new(:tr)
    Struct.new(:thead, :tbody, :tfoot).new(
      section.new([row, row]), section.new([row]), section.new([row])
    )
  end

  let(:renderer) do
    described_class.new(
      resolver: nil, context: IsoDoc::Iso::Docx::Context.new,
      inline_renderer: nil, walker: nil
    )
  end

  it "emits repeating header properties only for rows in the table head" do
    builder = Uniword::Builder::TableBuilder.new
    renderer.build_table_sections(table, builder)

    rows = Nokogiri::XML(builder.model.to_xml).xpath("//*[local-name()='tr']")
    expect(rows.map { |r| !!r.at_xpath(".//*[local-name()='tblHeader']") })
      .to eq([true, true, false, false])
  end
end
