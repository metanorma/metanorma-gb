# frozen_string_literal: true

require_relative "../../spec_helper"
require "yaml"

RSpec.describe Set2025 do
  let(:data_dir) { File.expand_path("../../../data/gb", __dir__) }
  let(:mapping) do
    YAML.safe_load_file(File.join(data_dir, "style_mapping.yml"))
  end
  let(:templates) do
    YAML.safe_load_file(File.join(data_dir, "style_inventory.yml"))
      .fetch("templates")
  end
  let(:block_styles) do
    {
      "标准文件_注：" => "note",
      "标准文件_注×：" => "note[numbered]",
      "标准文件_英文注：" => "note[@language=en]",
      "标准文件_英文注×：" => "note[numbered][@language=en]",
      "标准文件_示例：" => "example",
      "标准文件_示例×：" => "example[numbered]",
      "标准文件_图表脚注" => %w[figure/footnote table/footnote],
      "图表脚注说明" => %w[figure/footnote table/footnote],
      "标准文件_正文图标题" => "figure/name",
      "标准文件_正文表标题" => "table/name",
      "标准文件_正文英文图标题" => "figure/name[@language=en]",
      "标准文件_正文英文表标题" => "table/name[@language=en]",
      "标准文件_附录图标题" => "annex/figure/name",
      "标准文件_附录表标题" => "annex/table/name",
      "标准文件_表格" => "table//p",
      "标准文件_术语条一" => "term[1]",
      "标准文件_术语条二" => "term[2]",
      "标准文件_术语条三" => "term[3]",
      "标准文件_术语条四" => "term[4]",
      "标准文件_术语条五" => "term[5]",
      "标准文件_来源" => "term/termsource",
      "标准文件_参考文献条目" => "bibliography/bibitem",
      "标准文件_索引标题" => "indexsect/title",
      "标准文件_索引字母" => "indexsect/letter",
      "标准文件_索引项" => "indexsect/index",
    }
  end

  it "maps the supported block styles to their constructs" do
    expect(mapping.fetch("constructs")).to include(block_styles)
  end

  it "maps the continued-table style to the continued-table caption" do
    expect(mapping.fetch("constructs")["标准文件_表格续"])
      .to eq("table/name[continued]")
  end

  it "keeps the mapped continued-table style out of todo" do
    expect(mapping.fetch("todo")).not_to have_key("标准文件_表格续")
  end

  it "lists every requested block style in each template inventory" do
    expected = block_styles.keys + ["标准文件_表格续"]
    templates.each do |template|
      names = template.fetch("styles").map { |style| style.fetch("name") }
      expect(names).to include(*expected), template.fetch("file")
    end
  end
end
