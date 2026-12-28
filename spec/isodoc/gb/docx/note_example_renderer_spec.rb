# frozen_string_literal: true

require_relative "../../../spec_helper"
require_relative "../../../../lib/isodoc/gb/docx/renderers/blocks"
require "zip"

RSpec.describe IsoDoc::Gb::Docx::Renderers::BlocksRenderer do # rubocop:disable RSpec/SpecFilePathFormat
  let(:renderer) do
    iso = IsoDoc::Iso::Docx
    context = iso::Context.new
    mapping = IsoDoc::Iso::DocxStyleMapping.new(template: :dis)
    resolver = iso::StyleResolver.new(mapping, context)
    inline = iso::InlineRenderer.new(context, resolver, document)
    described_class.new(document: document, template: template,
                        context: context, resolver: resolver,
                        inline_renderer: inline, walker: self)
  end
  let(:inventory) do
    YAML.safe_load_file(File.join(IsoDoc::Gb::Docx::Numbering::DATA_DIR,
                                  "style_inventory.yml"))
      .fetch("templates").find { |entry| entry.fetch("key") == template }
  end
  let(:document) do
    path = File.join(IsoDoc::Gb::Docx::Numbering::DATA_DIR,
                     "templates/set2025", inventory.fetch("file"))
    builder = Uniword::Builder::DocumentBuilder.new
    model = Uniword::Wordprocessingml
    Zip::File.open(path) do |zip|
      Lutaml::Model::AdapterScope.with(xml: :nokogiri) do
        builder.model.numbering_configuration = model::NumberingConfiguration
          .from_xml(zip.read("word/numbering.xml"))
        builder.model.styles_configuration = model::StylesConfiguration
          .from_xml(zip.read("word/styles.xml"))
      end
    end
    builder
  end
  let(:paragraphs) do
    Nokogiri::XML(document.model.to_xml).xpath("//w:body/w:p", namespaces)
  end

  def text(paragraph)
    paragraph.xpath(".//w:t", namespaces).text
  end

  def namespaces
    Set2025::DocxPackage::NAMESPACES
  end

  def block(tag, content = "<p>First <em>text</em></p>")
    xml = "<#{tag} id='#{tag}1'>#{content}</#{tag}>"
    components = Metanorma::Document::Components
    model = if tag == "note"
              components::Blocks::NoteBlock
            else
              components::AncillaryBlocks::ExampleBlock
            end
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) { model.from_xml(xml) }
  end

  def footnote
    model = Metanorma::Document::Components::Inline::FnElement
    Lutaml::Model::AdapterScope.with(xml: :nokogiri) do
      model.from_xml('<fn reference="a"><p>First <em>text</em></p></fn>')
    end
  end

  def property(paragraph, path)
    paragraph.at_xpath("w:pPr/w:#{path.gsub('/', '/w:')}/@w:val",
                       namespaces)&.value
  end

  def style_id(name)
    inventory.fetch("styles").find { |entry| entry.fetch("name") == name }
      .fetch("id")
  end

  def numbering(paragraph)
    configuration = document.model.numbering_configuration
    instance = configuration.get_instance(property(paragraph,
                                                   "numPr/numId").to_i)
    level = configuration.get_definition(instance.abstract_num_id).levels
      .find { |entry| entry.ilvl == property(paragraph, "numPr/ilvl").to_i }
    [instance, level]
  end

  # rubocop:disable-next RSpec/ExampleLength, RSpec/MultipleExpectations
  %w[national guidance local sector enterprise group].each do |key|
    context "with the #{key} template" do
      let(:template) { key }

      it "uses the English styles and labels for single and numbered notes" do
        single = block("note", "<fmt-name>NOTE:</fmt-name><p>First</p>")
        numbered = block("note", "<fmt-name>NOTE 2:</fmt-name><p>Next</p>")
        renderer.render_note(single, document, clause: "one", numbered: false)
        renderer.render_note(numbered, document, clause: "two")

        expect(paragraphs.map do |para|
          [property(para, "pStyle"), property(para, "numPr/numId"), text(para)]
        end).to eq([
                     [style_id("标准文件_英文注："), "0", "NOTE: First"],
                     [style_id("标准文件_英文注×："), "0", "NOTE 2: Next"],
                   ])
      end

      it "uses the template's unnumbered 注： label for a single note" do
        renderer.render_note(block("note"), document, clause: "one",
                                                      numbered: false)
        _, level = numbering(paragraphs.first)

        expect([property(paragraphs.first, "pStyle"), level.numFmt.val,
                level.lvlText.val, text(paragraphs.first)])
          .to eq([style_id("标准文件_注："), "none", "%1注：", "First text"])
      end

      %w[note example].freeze.each do |family|
        it "numbers #{family}s together and restarts in each clause" do
          %w[one one two one].freeze.each do |clause|
            renderer.public_send("render_#{family}", block(family), document,
                                 clause: clause)
          end
          instances = paragraphs.map { |para| numbering(para).first }
          resolved = IsoDoc::Gb::Docx::Numbering.new(template: template)
            .resolve(family)
          levels = paragraphs.map { |para| numbering(para).last }

          expect(instances.map(&:num_id).uniq.size).to eq(2)
          expect(instances.values_at(0, 1, 3).map(&:num_id).uniq.size).to eq(1)
          expect(instances.map do |instance|
            instance.lvl_overrides.first.startOverride.val
          end)
            .to eq([1, 1, 1, 1])
          expect(levels.map do |level|
            [level.lvlText.val, level.numFmt.val]
          end.uniq)
            .to eq([[resolved.fetch(:text), "decimal"]])
          expect(paragraphs.map { |para| property(para, "pStyle") }.uniq)
            .to eq([resolved.fetch(:style_id)])
        end
      end

      it "uses 示例后续 without numbering for every later example paragraph" do
        example = block("example", "<p>First</p><p>Second</p><p>Third</p>")
        renderer.render_example(example, document, clause: "one")

        expect(paragraphs.map { |para| property(para, "pStyle") })
          .to eq([style_id("标准文件_示例×："), *[style_id("标准文件_示例后续")] * 2])
        expect(paragraphs.drop(1).map { |para| property(para, "numPr/numId") })
          .to eq(%w[0 0])
        expect(paragraphs.map { |para| para.xpath(".//w:t", namespaces).text })
          .to eq(%w[First Second Third])
      end

      it "uses lettered template numbering for table and figure footnotes" do
        # Footnote bodies are rendered below the table/figure, not in Word's
        # page-footnote part. The owner provides the numbering scope.
        %w[table table figure].freeze.each do |scope|
          renderer.render_footnote(footnote, document, scope: scope)
        end
        pairs = paragraphs.map { |para| numbering(para) }

        expect(pairs.map do |_, level|
          [level.numFmt.val, level.lvlText.val]
        end.uniq)
          .to eq([["lowerLetter", "%1"]])
        expect(pairs.map { |instance, _| instance.num_id }.uniq.size).to eq(2)
        expect(paragraphs.map { |para| property(para, "pStyle") }.uniq)
          .to eq([style_id("标准文件_图表脚注")])
        expect(paragraphs.map { |para| para.xpath(".//w:t", namespaces).text })
          .to eq(Array.new(3, "First text"))
      end
    end
  end
end
