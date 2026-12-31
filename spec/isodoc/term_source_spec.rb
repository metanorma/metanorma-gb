require "spec_helper"
require "tmpdir"

require_relative "../../lib/metanorma/gb/document"
require_relative "../../lib/metanorma/gb/html"
require "metanorma/html/generator"

RSpec.describe Metanorma::Gb do # rubocop:disable RSpec/SpecFilePathFormat
  def render_source(identifier, locality, xml_identifier: nil, xml_type: nil)
    source = <<~ADOC
      = Test
      :nodoc:
      :novalid:
      :no-isobib:
      :language: zh
      :script: Hans

      == 术语和定义

      === 测试

      定义。

      [.source]
      <<gb#{locality}>>

      [bibliography]
      == 参考文献

      * [[[gb,#{identifier}]]]
    ADOC
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        semantic = Asciidoctor.convert(source, backend: :gb,
                                               header_footer: true)
        if xml_type
          semantic = semantic.sub(
            "<docidentifier>#{identifier}</docidentifier>",
            %(<docidentifier type="#{xml_type}" primary="true">) +
              "#{xml_identifier}</docidentifier>",
          )
        end
        presentation = Metanorma::Gb::Presentation::XMLConvert.new({})
          .convert("test", semantic, true)
        model = Metanorma::Gb::Document::Root.from_xml(presentation)
        Nokogiri::HTML(Metanorma::Html::Generator.generate(model))
      end
    end
  end

  ["GB/T 1.1—2020", "GB/T 1.1-2020"].each do |identifier|
    it "renders #{identifier} as a term source identifier in HTML" do
      page = render_source(identifier, "")
      expect(page.at(".term-source").text.tr("\u00a0", " ").strip)
        .to eq("［来源：GB/T 1.1—2020］")
    end

    it "retains the clause locality for #{identifier} in HTML" do
      page = render_source(identifier, ",clause=3.1")
      expect(page.at(".term-source").text.tr("\u00a0", " ").strip)
        .to eq("［来源：GB/T 1.1—2020，  3.1］")
    end
  end

  ["GM/T 0051—2016", "GM/Z 4001"].each do |identifier|
    it "renders #{identifier} as a term source identifier in HTML" do
      page = render_source(identifier, "")
      expect(page.at(".term-source").text.tr("\u00a0", " ").strip)
        .to eq("［来源：#{identifier}］")
    end

    it "retains the clause locality for #{identifier} in HTML" do
      page = render_source(identifier, ",clause=3.1")
      expect(page.at(".term-source").text.tr("\u00a0", " ").strip)
        .to eq("［来源：#{identifier}，  3.1］")
    end
  end

  # relaton-gb typed records carry docidentifier type="Chinese Standard";
  # the type names the series, it is not a publisher prefix to print
  it "renders a Chinese Standard typed docidentifier in a term source" do
    page = render_source("GB/T 1.1—2020", ",clause=3.1",
                         xml_identifier: "GB/T 1.1-2020",
                         xml_type: "Chinese Standard")
    expect(page.at(".term-source").text.tr("\u00a0", " ").strip)
      .to eq("［来源：GB/T 1.1—2020，  3.1］")
  end
end
