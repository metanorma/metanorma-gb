# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/isodoc/gb/docx/renderers/list"
require "zip"

RSpec.describe IsoDoc::Gb::Docx::Renderers::ListRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  let(:context) { IsoDoc::Iso::Docx::Context.new }
  let(:renderer) do
    iso = IsoDoc::Iso::Docx
    mapping = IsoDoc::Iso::DocxStyleMapping.new(template: :dis)
    resolver = iso::StyleResolver.new(mapping, context)
    inline = iso::InlineRenderer.new(context, resolver, document)
    described_class.new(document: document, context: context,
                        resolver: resolver, inline_renderer: inline,
                        walker: self)
  end
  let(:template_parts) do
    path = File.expand_path(
      "../../../../data/gb/templates/set2025/国家标准_GB-T.dotx", __dir__
    )
    Zip::File.open(path) do |zip|
      %w[numbering styles].to_h { |part| [part, zip.read("word/#{part}.xml")] }
    end
  end
  let(:document) do
    builder = Uniword::Builder::DocumentBuilder.new
    model = Uniword::Wordprocessingml
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) do
      builder.model.numbering_configuration =
        model::NumberingConfiguration
          .from_xml(template_parts.fetch("numbering"))
      builder.model.styles_configuration =
        model::StylesConfiguration.from_xml(template_parts.fetch("styles"))
    end
    builder
  end
  let(:paragraphs) do
    Nokogiri::XML(document.model.to_xml).xpath("//w:body/w:p", namespaces)
  end

  def namespaces
    Set2025::DocxPackage::NAMESPACES
  end

  def list(tag, type = nil, start: nil)
    lists = Metanorma::Document::Components::Lists
    model = tag == "ol" ? lists::OrderedList : lists::UnorderedList
    xml = <<~XML
      <#{tag}#{%( type="#{type}") if type}#{%( start="#{start}") if start}>
        <li><p>First item</p><p>Continued text</p></li>
        <li><p>Second item</p></li>
      </#{tag}>
    XML
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) { model.from_xml(xml) }
  end

  def at_depth(depth, &block)
    return yield if depth.zero?

    context.with_list { at_depth(depth - 1, &block) }
  end

  def properties(paragraph)
    %w[pStyle numPr/ilvl numPr/numId].map do |path|
      paragraph.at_xpath("w:pPr/w:#{path.sub('/', '/w:')}/@w:val",
                         namespaces)&.value
    end
  end

  def template_level(num_id, ilvl)
    numberings = Nokogiri::XML(template_parts.fetch("numbering"))
    abstract_id = numberings.at_xpath(
      "//w:num[@w:numId='#{num_id}']/w:abstractNumId/@w:val", namespaces
    ).value
    numberings.at_xpath(
      "//w:abstractNum[@w:abstractNumId='#{abstract_id}']" \
      "/w:lvl[@w:ilvl='#{ilvl}']",
      namespaces,
    )
  end

  {
    "dash" => ["ul", nil, "30", [["af2", "%1——", "none"],
                                 ["2", "\uF0B7", "none"],
                                 ["af3", "\uF075", "bullet"]]],
    "decimal" => ["ol", "arabic", "20", [["aff9", "%1)", "decimal"]]],
    "alpha" => ["ol", "alphabet", "23", [["af5", "%1)", "lowerLetter"],
                                         ["af6", "%2)", "decimal"],
                                         ["af7", "(%3)", "decimal"]]],
    "roman-upper" => ["ol", "roman_upper", "16",
                      [["aff1", "%1)", "upperRoman"]]],
    "roman-lower" => ["ol", "roman", "17", [["ae", "%1)", "lowerRoman"]]],
    "boxed" => ["ol", "boxed", "3", [["ad", "[%1]", "decimal"]]],
    "bullet" => ["ul", "bullet", "29", [["21", "\uF075", "bullet"]]],
  }.each do |family, (tag, type, source_id, levels)|
    levels.each_with_index do |(style, marker, format), depth|
      context "with #{family} at depth #{depth}" do
        before do
          node = list(tag, type)
          at_depth(depth) do
            renderer.render(node, document, type: (type if tag == "ul"))
          end
        end

        it "uses the template style, level, marker, and numbering format" do
          style_id, ilvl, num_id = properties(paragraphs.first)
          level = rendered_level(num_id, ilvl)

          expect([style_id, ilvl, level.lvlText.val, level.numFmt.val])
            .to eq([style, depth.to_s, marker, format])
        end

        it "aligns the unnumbered continuation with the template text indent" do
          left = template_level(source_id, depth)
            .at_xpath("w:pPr/w:ind/@w:left", namespaces).value
          expect(continuation_properties(paragraphs[1]))
            .to eq([style, "0", { "left" => left, "hanging" => "0" },
                    "Continued text"])
        end
      end
    end
  end

  { "dash" => 1, "bullet" => 0 }.each do |family, depth|
    it "clears the hanging indent inherited from #{family} at depth #{depth}" do
      at_depth(depth) { renderer.render(list("ul"), document, type: family) }
      style_id = properties(paragraphs[1]).first

      expect([style_hanging(style_id), paragraph_hanging(paragraphs[1])])
        .to match([a_value > 0, "0"])
    end
  end

  def style_hanging(style_id)
    styles = Nokogiri::XML(template_parts.fetch("styles"))
    styles.at_xpath(
      "//w:style[@w:styleId='#{style_id}']/w:pPr/w:ind/@w:hanging", namespaces
    ).value.to_i
  end

  def paragraph_hanging(paragraph)
    paragraph.at_xpath("w:pPr/w:ind/@w:hanging", namespaces)&.value
  end

  def rendered_level(num_id, ilvl)
    numbering = document.model.numbering_configuration
    numbering.get_definition_for_num_id(num_id.to_i)
      .levels.find { |entry| entry.ilvl == ilvl.to_i }
  end

  def dispatch(node, doc)
    renderer.render(node, doc)
  end

  def continuation_properties(paragraph)
    indent = paragraph.at_xpath("w:pPr/w:ind", namespaces)
    attributes = indent.attribute_nodes.to_h { |attr| [attr.name, attr.value] }
    [*properties(paragraph).values_at(0, 2), attributes,
     paragraph.xpath(".//w:t", namespaces).text]
  end

  context "with the registered GB list renderers" do
    def render_wrapped(klass, node, depth: 0)
      iso = IsoDoc::Iso::Docx
      resolver = iso::StyleResolver.new(
        IsoDoc::Iso::DocxStyleMapping.new(template: :dis), context
      )
      wrapper = klass.new(
        template: "national", context: context, resolver: resolver,
        inline_renderer: iso::InlineRenderer.new(context, resolver, document),
        walker: self
      )
      at_depth(depth) { wrapper.render(node, document) }
    end

    def style_name(id)
      Nokogiri::XML(template_parts.fetch("styles")).at_xpath(
        "//w:style[@w:styleId='#{id}']/w:name/@w:val", namespaces
      ).value
    end

    it "styles a boxed list item as 标准文件_方框数字列项" do
      render_wrapped(IsoDoc::Gb::Docx::Renderers::OrderedListRenderer,
                     list("ol", "boxed"))

      expect(style_name(properties(paragraphs.first).first))
        .to eq("标准文件_方框数字列项")
    end

    it "styles nested unordered items as 一级项, 二级项 and 三级项" do
      klass = IsoDoc::Gb::Docx::Renderers::UnorderedListRenderer
      3.times { |depth| render_wrapped(klass, list("ul"), depth: depth) }
      names = paragraphs.each_slice(3)
        .map { |group| style_name(properties(group[0]).first) }

      expect(names).to eq(%w[标准文件_一级项 标准文件_二级项2 标准文件_三级项])
    end
  end

  { "dash" => "30", "bullet" => "29" }.each do |family, template_id|
    it "keeps template numId #{template_id} for an unordered #{family} list" do
      2.times do
        renderer.render(list("ul"), document, type: family)
      end
      ids = paragraphs.map { |p| properties(p).last }.uniq - ["0"]

      expect(ids).to eq([template_id])
    end
  end

  it "shares a fresh numbering instance across the items of each list" do
    2.times { renderer.render(list("ol", "arabic"), document) }
    ids = paragraphs.to_a.values_at(0, 2, 3, 5).map { |p| properties(p).last }

    expect([ids.uniq.size, ids.tally.values, ids.include?("20")])
      .to eq([2, [2, 2], false])
  end

  def restart_values(*indices)
    configuration = document.model.numbering_configuration
    numbering = Nokogiri::XML(configuration.to_xml(encoding: "UTF-8"))
    indices.map do |index|
      _, level, id = properties(paragraphs[index])
      numbering.at_xpath(
        "//w:num[@w:numId='#{id}']/w:lvlOverride[@w:ilvl='#{level}']" \
        "/w:startOverride/@w:val", namespaces
      )&.value
    end
  end

  it "explicitly restarts each separate decimal list at the template start" do
    2.times { renderer.render(list("ol", "arabic"), document) }
    start = template_level("20", 0).at_xpath("w:start/@w:val", namespaces).value

    expect(restart_values(0, 3)).to eq([start, start])
  end

  it "writes the explicit start on the nested list's active level" do
    at_depth(1) { renderer.render(list("ol", "arabic", start: 7), document) }

    expect(restart_values(0)).to eq(["7"])
  end

  def nested_list
    xml = <<~XML
      <ol type="alphabet">
        <li>
          <p>Outer item</p>
          <ol type="arabic"><li><p>Inner item</p><p>Inner text</p></li></ol>
          <p>Outer text</p>
        </li>
      </ol>
    XML
    model = Metanorma::Document::Components::Lists::OrderedList
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) { model.from_xml(xml) }
  end

  it "resumes the outer continuation style after a nested decimal list" do
    renderer.render(nested_list, document)
    styles_and_levels = paragraphs.map { |p| properties(p).first(2) }

    expect(styles_and_levels)
      .to eq([%w[af5 0], %w[af6 1], %w[af6 0], %w[af5 0]])
  end
end
