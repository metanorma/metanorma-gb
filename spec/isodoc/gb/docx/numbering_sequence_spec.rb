# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/metanorma/gb/docx/renderers/list"

# Both the template and the rendered XML parts are needed for these comparisons.
# rubocop:disable-next RSpec/MultipleMemoizedHelpers
RSpec.describe Metanorma::Gb::Docx::Renderers::ListRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  let(:data_dir) { Metanorma::Gb::Docx::Numbering::DATA_DIR }
  let(:inventory) do
    YAML.safe_load_file(File.join(data_dir, "style_inventory.yml"))
      .fetch("templates").find { |entry| entry.fetch("key") == "national" }
  end
  let(:mapping) do
    YAML.safe_load_file(File.join(data_dir, "style_mapping.yml"))
      .fetch("constructs")
  end
  let(:template_parts) do
    path = File.join(data_dir, "templates/set2025", inventory.fetch("file"))
    Zip::File.open(path) do |zip|
      %w[numbering styles].to_h { |part| [part, zip.read("word/#{part}.xml")] }
    end
  end
  let(:document) do
    builder = Uniword::Builder::DocumentBuilder.new
    model = Uniword::Wordprocessingml
    builder.model.numbering_configuration =
      model::NumberingConfiguration.from_xml(template_parts.fetch("numbering"))
    builder.model.styles_configuration =
      model::StylesConfiguration.from_xml(template_parts.fetch("styles"))
    builder
  end
  let(:renderer) do
    iso = Metanorma::Iso::Docx
    context = iso::Context.new
    mapping = Metanorma::Iso::DocxStyleMapping.new(template: :dis)
    resolver = iso::StyleResolver.new(mapping, context)
    inline = iso::InlineRenderer.new(context, resolver, document)
    dispatch = ->(list, doc) { renderer.render(list, doc) }
    described_class.new(
      document: document, context: context, resolver: resolver,
      inline_renderer: inline, walker: iso::Renderers::Walker.new(dispatch)
    )
  end
  let(:sample) do
    path = File.expand_path("../../../fixtures/gb/docx/set2025_numbering.xml",
                            __dir__)
    Nokogiri::XML(File.read(path))
  end
  let(:template_numbering) do
    Nokogiri::XML(template_parts.fetch("numbering"))
  end
  let(:output_numbering) do
    configuration = document.model.numbering_configuration
    Nokogiri::XML(configuration.to_xml(encoding: "UTF-8"))
  end
  let(:fixture_document) do
    fixture = Nokogiri::XML(<<~XML)
      <w:document xmlns:w="#{namespaces.fetch('w')}"><w:body/></w:document>
    XML
    body = fixture.at_xpath("//w:body", namespaces)
    rendered = Nokogiri::XML(document.model.to_xml)
    rendered.xpath("//w:body/w:p", namespaces).each { |p| body.add_child(p) }
    fixture
  end
  let(:paragraphs) { fixture_document.xpath("//w:body/w:p", namespaces) }

  before do
    lists = Metanorma::Document::Components::Lists
    types = { "ol" => lists::OrderedList, "ul" => lists::UnorderedList }
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) do
      sample.root.element_children.each do |node|
        renderer.render(types.fetch(node.name).from_xml(node.to_xml), document)
      end
    end
  end

  def namespaces
    Set2025::DocxPackage::NAMESPACES
  end

  def value(node, path)
    node.at_xpath(path, namespaces)&.value
  end

  def paragraph(label)
    paragraphs.find { |p| p.xpath(".//w:t", namespaces).text == label } ||
      raise("Missing list paragraph: #{label}")
  end

  def numbering_id(paragraph)
    value(paragraph, "w:pPr/w:numPr/w:numId/@w:val")
  end

  def instance(numbering, id)
    numbering.at_xpath("/w:numbering/w:num[@w:numId='#{id}']", namespaces)
  end

  def abstract_id(instance)
    value(instance, "w:abstractNumId/@w:val")
  end

  def template_style(construct, depth, num_id: nil)
    inventory.fetch("styles").find do |style|
      style["num_id"] && (!num_id || style["num_id"] == num_id) &&
        style.fetch("ilvl", "0") == depth.to_s &&
        Array(mapping[style.fetch("name")]).include?(construct)
    end
  end

  def level_definition(numbering, source, level)
    id = abstract_id(source)
    path = "/w:numbering/w:abstractNum[@w:abstractNumId='#{id}']"
    numbering.at_xpath("#{path}/w:lvl[@w:ilvl='#{level}']", namespaces)
  end

  def template_level(style)
    source = instance(template_numbering, style.fetch("num_id"))
    level_definition(template_numbering, source, style.fetch("ilvl", "0"))
  end

  def numbering_for(paragraph)
    id = numbering_id(paragraph)
    level = value(paragraph, "w:pPr/w:numPr/w:ilvl/@w:val")
    rendered = instance(output_numbering, id)
    definition = level_definition(output_numbering, rendered, level)
    [style_id(paragraph), level, abstract_id(rendered),
     start_override(rendered, level), level_format(definition)]
  end

  def expected_properties(style)
    source = instance(template_numbering, style.fetch("num_id"))
    definition = template_level(style)
    level = value(definition, "@w:ilvl")
    start = start_override(source, level) || value(definition, "w:start/@w:val")
    [style.fetch("id"), level, abstract_id(source), start,
     level_format(definition)]
  end

  def start_override(instance, level)
    value(instance, "w:lvlOverride[@w:ilvl='#{level}']/w:startOverride/@w:val")
  end

  def style_id(paragraph)
    value(paragraph, "w:pPr/w:pStyle/@w:val")
  end

  def continuation_properties(paragraph)
    [style_id(paragraph), numbering_id(paragraph),
     value(paragraph, "w:pPr/w:ind/@w:left")]
  end

  def level_format(level)
    %w[numFmt lvlText].map { |key| value(level, "w:#{key}/@w:val") }
  end

  families = {
    "Ordered" => %w[ol/li[letter] ol/li[decimal][level=2]
                    ol/li[paren-decimal][level=3]],
    "Unordered" => %w[ul/li[dash] ul/li[unmarked][level=2]
                      ul/li[bullet][level=3]],
  }
  def list_groups
    [
      [0, ["outer A", "outer B"]], [1, ["middle A", "middle B"]],
      [2, ["deep A", "deep B"]], [2, ["deep C"]], [1, ["middle C"]]
    ]
  end

  families.each do |family, constructs|
    context "with the #{family.downcase} list" do
      let(:template_styles) do
        # The third-level binding identifies the three-level template list.
        # The mapping also has dash styles that belong to separate lists.
        source = template_style(constructs.last, constructs.size - 1)
        constructs.each_with_index.map do |construct, depth|
          template_style(construct, depth, num_id: source.fetch("num_id"))
        end
      end
      let(:groups) do
        list_groups.map do |depth, labels|
          [depth, labels.map { |label| paragraph("#{family} #{label}") }]
        end
      end

      it "keeps the document order including the continuation" do
        labels = paragraphs.map { |p| p.xpath(".//w:t", namespaces).text }
        expected = sample.xpath("//p").map(&:text)
        expect(labels).to eq(expected)
      end

      it "continues within each list and restarts under a new parent" do
        ids = groups.map { |_, items| items.map { |p| numbering_id(p) }.uniq }
        expect([ids.map(&:size), ids.flatten.uniq.size])
          .to eq([Array.new(groups.size, 1), groups.size])
      end

      it "uses the template style, level, list definition, and restart value" do
        groups.each do |depth, items|
          expected = expected_properties(template_styles.fetch(depth))
          expect(items.map { |item| numbering_for(item) }).to all(eq(expected))
        end
      end

      it "uses list instances separate from the template instances" do
        ids = groups.flat_map { |_, items| items.map { |p| numbering_id(p) } }
        expect(ids & template_styles.map { |style| style.fetch("num_id") })
          .to be_empty
      end

      it "aligns the unnumbered continuation with the numbered item text" do
        style = template_styles.last
        left = template_level(style).at_xpath("w:pPr/w:ind/@w:left", namespaces)
        expect(continuation_properties(paragraph("#{family} continuation")))
          .to eq([style.fetch("id"), "0", left.value])
      end
    end
  end
end
