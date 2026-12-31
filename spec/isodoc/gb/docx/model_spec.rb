# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/metanorma/gb/docx/model"

RSpec.describe Metanorma::Gb::Docx::Model do # rubocop:disable RSpec/SpecFilePathFormat
  let(:xml) do
    File.read(File.expand_path("../../../fixtures/gb/docx/presentation.xml",
                               __dir__))
  end
  let(:root) { described_class::Root.from_xml(xml) }
  let(:cover) { root.cover }

  it "reads all ICS and CCS codes in document order" do
    expect(cover).to have_attributes(ics: %w[59.060.10 59.060],
                                     ccs: %w[W11 W10])
  end

  it "reads the standard number and titles in both languages" do
    expect(cover).to have_attributes(docidentifier: "GB/T 20223—2026",
                                     title_zh: "棉短绒", title_en: "Cotton linter")
  end

  it "reads the adoption level and its plain source identifier" do
    expect(cover).to have_attributes(conformity_level: :idt,
                                     conformity_source: "ISO 10390-1:2016")
  end

  { "equivalent" => :mod, "nonequivalent" => :neq }.each do |text, level|
    it "maps #{text} to #{level}" do
      model = described_class::Root.from_xml(xml.sub("identical", text))
      expect(model.cover.conformity_level).to eq(level)
    end
  end

  it "recognizes the standard partly superseded by this document" do
    expect(cover).to have_attributes(supersedes: ["GB/T 20223-2006"],
                                     partly_supersedes?: true)
  end

  it "reads the issuer in the current language and both publication dates" do
    expect(cover).to have_attributes(issuer: "国家市场监督管理总局",
                                     issue_date: "2026-12-20",
                                     implementation_date: "2027-07-01")
  end

  it "keeps the stage code and the explicit draft category" do
    expect(cover).to have_attributes(stage: "30",
                                     draft_category: "review-discussion")
  end

  it "binds the foreword and introduction within the preface" do
    expect(root.preface).to have_attributes(
      foreword: [have_attributes(id: "fw")],
      introduction: have_attributes(id: "intro"),
    )
  end

  it "exposes clauses, annexes and references", :aggregate_failures do
    expect(root.sections.clause.map(&:id)).to eq(["scope"])
    expect(root.annex.map(&:id)).to eq(%w[a b])
    expect(root.bibliography.references.map(&:id)).to eq(["refs"])
  end

  context "with only a publication stage" do
    let(:xml) do
      <<~XML
        <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="presentation" flavor="gb">
          <bibdata type="standard"><status><stage>published</stage></status></bibdata>
        </metanorma>
      XML
    end

    it "keeps the textual stage without inventing dates or a category" do
      expect(cover).to have_attributes(
        stage: "published", draft_category: nil,
        issue_date: nil, implementation_date: nil
      )
    end

    it "leaves optional classifications, issuer and relations absent" do
      expect(cover).to have_attributes(
        ics: [], ccs: [], issuer: nil, conformity_level: nil,
        conformity_source: nil, supersedes: [], partly_supersedes?: false
      )
    end
  end
end
