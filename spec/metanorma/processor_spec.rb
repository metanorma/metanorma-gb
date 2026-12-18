require "spec_helper"

require "metanorma"
require "fileutils"
require "tmpdir"
require "zip"

RSpec.describe Metanorma::Gb::Processor do

  registry = Metanorma::Registry.instance
  registry.register(Metanorma::Gb::Processor)
  processor = registry.find_processor(:gb)

  it "registers against metanorma" do
    expect(processor).not_to be nil
  end

  it "registers output formats against metanorma" do
    expect(processor.output_formats.sort.to_s).to be_xml_equivalent_to <<~"OUTPUT"
      [[:doc, "doc"], [:docx, "docx"], [:html, "html"], [:pdf, "pdf"], [:presentation, "presentation.xml"], [:rxl, "rxl"], [:xml, "xml"]]
    OUTPUT
  end

  it "registers version against metanorma" do
    expect(processor.version.to_s).to match(%r{^Metanorma::Gb })
  end

  it "renders standalone GB term-source lines as paragraph text" do
    source = <<~"INPUT"
      #{ASCIIDOC_BLANK_HDR}

      == Scope

      [来源：GM/T 0051—2016，3.2]

      Text.
    INPUT
    semantic = processor.input_to_isodoc(source, nil)
    expect(semantic).to include("[来源：GM/T 0051—2016，3.2]")
  end

  def write_presentation(processor)
    source = "#{ASCIIDOC_BLANK_HDR}\n== Scope\n\nProcessor body text.\n"
    semantic = processor.input_to_isodoc(source, nil)
    processor.output(semantic, "sample.xml", "sample.presentation.xml",
                     :presentation)
  end

  def compiled_body(processor, format, from_file)
    Dir.mktmpdir("gb-processor") do |dir|
      Dir.chdir(dir) do
        write_presentation(processor)
        xml = File.read("sample.presentation.xml") unless from_file
        processor.output(xml, "sample.presentation.xml", "sample.docx", format)
        Zip::File.open("sample.docx") do |zip|
          return Nokogiri::XML(zip.read("word/document.xml"))
        end
      end
    end
  end

  %i[doc docx].each do |format|
    it "uses presentation XML for #{format}" do
      expect(processor.use_presentation_xml(format)).to be true
    end
  end

  %i[doc docx].product([false, true]).each do |format, from_file|
    it "compiles #{format} from #{from_file ? 'a file' : 'XML'}" do
      document = compiled_body(processor, format, from_file)
      expect(document.xpath("//w:body//w:t").map(&:text))
        .to include("Processor body text.")
    end
  end

  def cli_source
    <<~ADOC
      = Document title
      Author
      :language: en
      :script: Latn
      :novalid:
      :no-pdf:

      == Scope

      Compiled body text.
    ADOC
  end

  def compile_doc
    Dir.mktmpdir("gb-compile") do |dir|
      Dir.chdir(dir) do
        File.write("sample.adoc", cli_source)
        Metanorma::Compile.new.compile(
          "sample.adoc", type: "gb", extension_keys: [:doc],
                         agree_to_terms: true
        )
        Zip::File.open("sample.doc") do |zip|
          Nokogiri::XML(zip.read("word/document.xml"))
        end
      end
    end
  end

  it "compiles the doc extension to a DOCX package with body text" do
    expect(compile_doc.xpath("//w:body//w:t").map(&:text))
      .to include("Compiled body text.")
  end

  def scoped_source(scope, prefix, mandate)
    attributes = ":scope: #{scope}\n:prefix: #{prefix}\n:mandate: #{mandate}"
    cli_source.sub(":novalid:", ":novalid:\n#{attributes}")
      .sub(":language: en", ":language: zh")
      .sub(":script: Latn", ":script: Hans")
  end

  def scoped_parts(zip)
    parts = zip.entries.select do |entry|
      entry.name.match?(%r{\Aword/header\d+\.xml\z})
    end
    headers = parts.map do |entry|
      Nokogiri::XML(zip.read(entry.name)).xpath("//w:t").text
    end
    [headers, Nokogiri::XML(zip.read("word/styles.xml")),
     Nokogiri::XML(zip.read("word/document.xml"))]
  end

  def compile_scoped_docx(scope, prefix, mandate, extensions)
    Dir.mktmpdir("gb-scope") do |dir|
      Dir.chdir(dir) do
        File.write("sample.adoc", scoped_source(scope, prefix, mandate))
        Metanorma::Compile.new.compile(
          "sample.adoc", type: "gb", extension_keys: extensions,
                         agree_to_terms: true
        )
        Zip::File.open("sample.docx") { |zip| scoped_parts(zip) }
      end
    end
  end

  def check_scope_styles(parts, scope, mandate)
    _headers, styles, document = parts
    if %w[group local].include?(scope)
      names = styles.xpath("//w:style[@w:type='character']/w:name/@w:val")
      expect(names.map(&:value)).to include("发布")
    end
    if mandate == "guidelines"
      expect(document.xpath("//w:body//w:t").text)
        .to include("中华人民共和国国家标准化指导性技术文件")
    end
  end

  [
    ["group", "T/ABC", "recommended", "T/ XXXX—XXXX"],
    ["local", "DB11", "recommended", "DBXX/T XXXX—XXXX"],
    ["national", "GB", "guidelines", "GB/Z XXXXX—XXXX"],
    ["national", "GB", "recommended", "GB/T XXXXX—XXXX"],
    ["sector", "JT", "recommended", "XX/T XXXXX—XXXX"],
    ["enterprise", "Q/ABC", "recommended", "Q/XXX XXXX—XXXX"],
  ].product([%i[xml docx],
             %i[docx]]).each do |(scope, prefix, mandate, header), extensions|
    it "routes #{scope}/#{mandate} with #{extensions.join(', ')}",
       :aggregate_failures do
      parts = compile_scoped_docx(scope, prefix, mandate, extensions)
      expect(parts.first).to include(header)
      expect(parts.last.xpath("//w:body//w:t").map(&:text))
        .to include("Compiled body text.")
      check_scope_styles(parts, scope, mandate)
    end
  end

  it "keeps an explicit GB authority among the organisation contributors" do
    input = ASCIIDOC_BLANK_HDR.sub(":nodoc:", ":authority: GB\n:nodoc:")
    xml = Nokogiri::XML(processor.input_to_isodoc(input, nil))
    xml.remove_namespaces!
    roles = xml.xpath("//bibdata/contributor[organization]/role/@type")
    expect(roles.map(&:value)).to eq(%w[publisher authority issuer])
  end

  it "generates IsoDoc XML from a blank document" do
    expect(processor.input_to_isodoc(<<~"INPUT", nil)).to be_xml_equivalent_to <<~"OUTPUT"

    #{ASCIIDOC_BLANK_HDR}
    INPUT
<?xml version="1.0" encoding="UTF-8"?>
<metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" version="#{Metanorma::Gb::VERSION}" schema-version="v2.3.0" flavor="gb">
<bibdata type="standard">



<contributor><role type="author"/><person>
<name><surname>Author</surname></name>
</person></contributor><contributor><role type="publisher"/><organization>
<name>GB</name>
</organization></contributor><contributor><role type="issuer"/><organization>
<name>General Administration of Quality Supervision, Inspection and Quarantine; Standardization Administration of China</name>
</organization></contributor><language>en</language><script>Latn</script><status><stage>published</stage></status><copyright><from>2026</from><owner><organization>
<name>General Administration of Quality Supervision, Inspection and Quarantine; Standardization Administration of China</name>
</organization></owner></copyright><ext><doctype>standard</doctype><structuredidentifier><project-number/></structuredidentifier><stagename>International standard</stagename><gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>mandatory</gbmandate><gbtopic>basic</gbtopic></gbtype></ext></bibdata><metanorma-extension><semantic-metadata><stage-published>false</stage-published></semantic-metadata>
<presentation-metadata><document-scheme>2024</document-scheme><toc-heading-levels>2</toc-heading-levels><html-toc-heading-levels>2</html-toc-heading-levels><doc-toc-heading-levels>3</doc-toc-heading-levels><pdf-toc-heading-levels>3</pdf-toc-heading-levels></presentation-metadata></metanorma-extension>
<boilerplate>
  
</boilerplate><preface><foreword><title>Foreword</title><p id="_d2c93ff8-9a46-7153-459e-69d1b27b82d4">Main drafters of this document: Author.</p></foreword></preface><sections> </sections>
</metanorma>
    OUTPUT
  end

end
