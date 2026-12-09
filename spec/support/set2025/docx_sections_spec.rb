require "spec_helper"

RSpec.describe Set2025::DocxSections do
  let(:template) do
    File.expand_path(
      "../../../reference-docs/gb-set2025/templates/国家标准_GB-T.dotx",
      __dir__,
    )
  end
  let(:sections) { described_class.new(template).sections }
  let(:body) { sections.last }

  it "returns two sections" do
    expect(sections.size).to eq 2
  end

  it "reads the title page flag per section" do
    expect(sections.map(&:title_page)).to eq [true, false]
  end

  it "reads the page number restart of the body section" do
    expect(body.page_number_type).to eq(start: "1")
  end

  it "reads the margins" do
    expect(body.margins).to include(top: 1928, left: 1134, gutter: 284)
  end

  it "resolves header references to their parts" do
    expect(body.headers["default"].target).to eq "word/header5.xml"
  end

  it "resolves footer references to their parts" do
    expect(body.footers["default"].target).to eq "word/footer4.xml"
  end

  it "finds STYLEREF in the body header" do
    expect(body.header_fields)
      .to include(a_string_matching(/\ASTYLEREF 标准文件_文件编号\b/))
  end

  it "finds PAGE in the body footer" do
    expect(body.footer_fields).to include(a_string_matching(/\APAGE\b/))
  end
end
