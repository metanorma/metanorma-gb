# frozen_string_literal: true

require_relative "../../spec_helper"

# Follow the existing spec/isodoc directory naming.
RSpec.describe Metanorma::Gb::Presentation::Set2025 do # rubocop:disable RSpec/SpecFilePathFormat
  mandates = [nil, "mandatory", "recommended", "guidelines", "unknown"]

  {
    "national" => ["national", "国家标准_GB-T.dotx", "GB/T"],
    "local" => ["local", "地方标准_DB.dotx", "DB"],
    "sector" => ["sector", "行业标准.dotx", "sector code + /T"],
    "enterprise" => ["enterprise", "企业标准_Q.dotx", "Q/ + enterprise code"],
    "group" => ["group", "团体标准_T.dotx", "T/ + social-organization code"],
  }.each do |scope, expected|
    mandates.each do |mandate|
      context "with #{scope}/#{mandate.inspect}" do
        let(:route) do
          if scope == "national" && mandate == "guidelines"
            ["guidance", "国家标准化指导性技术文件_GB-Z.dotx", "GB/Z"]
          else
            expected
          end
        end

        it "routes #{scope} with mandate #{mandate.inspect}" do
          template = described_class.template_for(scope, mandate)
          expect([template.key, template.file, template.prefix,
                  template.gbscope])
            .to eq([*route, scope])
        end
      end
    end
  end

  [nil, "", "unknown", "guidance"].product(
    [nil, "mandatory", "recommended", "guidelines", "unknown"],
  ).each do |scope, mandate|
    it "defaults #{scope.inspect}/#{mandate.inspect} to national" do
      expect(described_class.template_for(scope, mandate).key).to eq("national")
    end
  end

  it "defaults omitted metadata to national" do
    expect(described_class.template_for.key).to eq("national")
  end

  it "records the mandate for the guidance template" do
    expect(described_class.template_for("national", "guidelines").gbmandate)
      .to eq("guidelines")
  end
end
