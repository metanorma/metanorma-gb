# frozen_string_literal: true

require "spec_helper"

RSpec.describe Metanorma::Gb::Set2025::Router do
  {
    "national" => ["national", "recommended", "GB", "国家标准_GB-T.dotx",
                   "中华人民共和国国家标准"],
    "guidance" => ["national", "guidelines", "GB", "国家标准化指导性技术文件_GB-Z.dotx",
                   "中华人民共和国国家标准化指导性技术文件"],
    "local" => ["local", "recommended", "11", "地方标准_DB.dotx", "地方标准"],
    "sector" => ["sector", "recommended", "AQ", "行业标准.dotx", "中华人民共和国　　行业标准"],
    "enterprise" => ["enterprise", "mandatory", "ACME", "企业标准_Q.dotx", "企业标准"],
    "group" => ["group", "recommended", "SAC", "团体标准_T.dotx", "团体标准"],
  }.each do |key, (scope, mandate, prefix, file, designation)|
    it "selects the #{key} inventory entry and designation",
       :aggregate_failures do
      router = described_class.new(gbscope: scope, gbmandate: mandate,
                                   gbprefix: prefix)
      expect(router.template).to include("key" => key, "file" => file)
      expect(router.designation).to eq(designation)
      expect(router.style_id("标准称谓")).to eq("affff6")
    end
  end

  it "defaults missing scope and mandate to national and mandatory",
     :aggregate_failures do
    expect(described_class.new.template.fetch("key")).to eq("national")
    expect(described_class.new(gbmandate: "guidelines").template.fetch("key"))
      .to eq("guidance")
    expect(described_class.new(gbscope: "local").template.fetch("key"))
      .to eq("local")
  end

  it "routes professional and sector to the same template",
     :aggregate_failures do
    professional = described_class.new(gbscope: "professional")
    sector = described_class.new(gbscope: "sector")
    expect(professional.template).to eq(sector.template)
    expect(professional.designation).to eq(sector.designation)
  end

  it "accepts the legacy social-group scope" do
    expect(described_class.new(gbscope: "social-group").template.fetch("key"))
      .to eq("group")
  end

  %w[GB/Z GB/T T/SAC Q/ACME].each do |prefix|
    it "does not reinterpret prefix #{prefix} as scope or mandate" do
      router = described_class.new(gbscope: "national",
                                   gbmandate: "recommended", gbprefix: prefix)
      expect(router.template.fetch("key")).to eq("national")
    end
  end

  it "uses metadata defaults even when the prefix contains markers" do
    expect(described_class.new(gbprefix: "GB/Z").template.fetch("key"))
      .to eq("national")
  end

  [["unknown", "recommended"], ["national", "unknown"], ["", "mandatory"]]
    .each do |scope, mandate|
    it "rejects unsupported metadata #{scope.inspect}/#{mandate.inspect}" do
      message = "No SET 2025 template for gbscope=#{scope.inspect}, " \
                "gbmandate=#{mandate.inspect}"
      expect do
        described_class.new(gbscope: scope, gbmandate: mandate)
      end.to raise_error(ArgumentError, message)
    end
  end

  context "when templates have different IDs for the same cover style" do
    let(:national) { described_class.new }
    let(:local) { described_class.new(gbscope: "local") }

    before do
      local.template.fetch("styles").find do |style|
        style["name"] == "标准称谓"
      end["id"] = "local-cover"
    end

    it "looks up each ID in its own inventory entry" do
      expect([local.style_id("标准称谓"), national.style_id("标准称谓")])
        .to eq(["local-cover", "affff6"])
    end
  end

  it "reports a missing style in the selected template" do
    expect { described_class.new(gbscope: "local").style_id("absent") }
      .to raise_error(KeyError, /local.*absent/)
  end
end
