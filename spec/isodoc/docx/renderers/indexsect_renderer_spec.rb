# frozen_string_literal: true

require_relative "../../../spec_helper"
require "yaml"

# This contract checks template data before the renderer is wired.
# rubocop:disable RSpec/DescribeClass
RSpec.describe "SET 2025 index paragraph styles" do
  # rubocop:enable RSpec/DescribeClass
  let(:data_dir) { File.expand_path("../../../../data/gb", __dir__) }
  let(:constructs) do
    YAML.safe_load_file(File.join(data_dir, "style_mapping.yml"))
      .fetch("constructs")
  end
  let(:templates) do
    YAML.safe_load_file(File.join(data_dir, "style_inventory.yml"))
      .fetch("templates")
  end

  {
    "标准文件_索引标题" => "indexsect/title",
    "标准文件_索引字母" => "indexsect/letter",
    "标准文件_索引项" => "indexsect/index",
  }.each do |name, construct|
    it "maps #{construct} to #{name}" do
      expect(constructs.fetch(name)).to eq(construct)
    end

    it "provides a paragraph style ID for #{name} in every template" do
      style = a_hash_including("name" => name, "type" => "paragraph",
                               "id" => a_string_matching(/\S/))
      expect(templates.map { |template| template.fetch("styles") })
        .to all(include(style))
    end
  end
end
