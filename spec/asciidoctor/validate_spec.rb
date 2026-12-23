require "spec_helper"

RSpec.describe Metanorma::Gb::Converter do # rubocop:disable RSpec/SpecFilePathFormat
  # The run's log is the <docfile>.diagnostics.json report; compare on the
  # text of its messages.
  def diagnostics_of(input)
    FileUtils.rm_f "test.diagnostics.json"
    Asciidoctor.convert(input, backend: :gb, header_footer: true)
    return "" unless File.exist?("test.diagnostics.json")

    JSON.parse(File.read("test.diagnostics.json"))
      .fetch("diagnostics").map { |entry| entry["message"] }.join("\n")
  end

  def document(*attributes, body: "")
    <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      #{attributes.join("\n")}

      #{body}
    INPUT
  end

  def english_terms
    <<~BODY
      == Terms and Definitions

      === paddy
      [alt]#paddy#
      [deprecated]#paddy#
    BODY
  end

  def chinese_terms
    <<~BODY
      == Terms and Definitions

      === [zh]#XYZ paddy#
      alt:[[zh]#XYZ paddy#]
      deprecated:[[zh]#XYZ paddy#]
    BODY
  end

  def normative_reference(reference)
    <<~INPUT
      #{VALIDATING_BLANK_HDR}

      [bibliography]
      == Normative References
      * [[[XYZ,#{reference}]]] _Standard_
    INPUT
  end

  context "when xref_error.adoc compilation" do
    let(:log) { "spec/assets/xref_error.diagnostics.json" }

    around do |example|
      FileUtils.rm_f log
      example.run
      Dir["spec/assets/xref_error*"].each do |file|
        FileUtils.rm_f(file) unless file.match?(/adoc$/)
      end
    end

    def compile_xref_error
      Metanorma::Compile.new.compile("spec/assets/xref_error.adoc",
                                     type: "gb", install_fonts: false)
    end

    it "generates error file" do
      expect { compile_xref_error }
        .to change { File.exist?(log) }.from(false).to(true)
    end
  end

  it "Warns of illegal doctype" do
    log = diagnostics_of(document(":no-isobib:", ":mandate: heaven",
                                  ":doctype: pizza", body: "text"))
    expect(log).to include "heaven is not a recognised document type"
  end

  context "with a drafting explanation" do
    it "does not warn about the document type" do
      log = diagnostics_of(document(":no-isobib:",
                                    ":doctype: drafting-explanation",
                                    ":mandate: recommended", body: "text"))
      expect(log).not_to include "is not a recognised document type"
    end
  end

  it "Warns of illegal script" do
    log = diagnostics_of(document(":no-isobib:", ":script: pizza",
                                  body: "text"))
    expect(log).to include "pizza is not a recognised script"
  end

  it "does not warn when missing scope but scope inferred from prefix" do
    log = diagnostics_of(document(":mandate: guide", ":prefix: T/BBB"))
    expect(log).not_to include "GB: no scope supplied, defaulting to National"
  end

  it "warns when missing scope and scope not inferred from prefix" do
    log = diagnostics_of(document(":mandate: guide", ":prefix: K/BBB"))
    expect(log).to include "GB: no scope supplied, defaulting to National"
  end

  it "warns when missing prefix" do
    log = diagnostics_of(document(":mandate: guide"))
    expect(log).to include "GB: no prefix supplied, defaulting to GB"
  end

  it "warns when missing mandate" do
    log = diagnostics_of(document)
    expect(log).to include "GB: no mandate supplied, defaulting to mandatory"
  end

  it "warns when missing topic" do
    log = diagnostics_of(document(":mandate: guide"))
    expect(log).to include "GB: no topic supplied, defaulting to basic"
  end

  it "GB references is not a Non-ISO reference in Normative References" do
    log = diagnostics_of(normative_reference("NY 121"))
    expect(log).not_to include "non-ISO/IEC reference is allowed as normative"
  end

  it "warns about an unrecognised scope" do
    log = diagnostics_of(document(":scope: regional", ":prefix: XX"))
    expect(log).to include "regional is not a recognised scope"
  end

  it "warns about improper group standard prefix" do
    log = diagnostics_of(document(":scope: group", ":prefix: ABCDEFG"))
    expect(log).to include "is improperly formatted for group standards"
  end

  it "warns about improper enterprise standard prefix" do
    log = diagnostics_of(document(":scope: enterprise", ":prefix: AbCD"))
    expect(log).to include "is improperly formatted for enterprise standards"
  end

  it "warns about improper sector standard prefix" do
    log = diagnostics_of(document(":scope: sector", ":prefix: GJB"))
    expect(log).to include "is not a legal sector standard prefix"
  end

  it "warns about improper local standard prefix" do
    log = diagnostics_of(document(":scope: local", ":prefix: GJB"))
    expect(log).to include "is not a legal local standard prefix"
  end

  it "warns about improper national standard prefix" do
    log = diagnostics_of(document(":scope: national", ":prefix: NY"))
    expect(log).to include "is not a legal national standard prefix"
  end

  it "warns about no issuer for enterprise standard" do
    log = diagnostics_of(document(":scope: enterprise", ":prefix: ABC"))
    expect(log).to include "No issuer provided for enterprise standard"
  end

  it "warns about English-only preferred" do
    log = diagnostics_of(document(body: english_terms))
    expect(log).to include "preferred term paddy has no Chinese counterpart"
  end

  it "warns about English-only admitted" do
    log = diagnostics_of(document(body: english_terms))
    expect(log).to include "admitted term paddy has no Chinese counterpart"
  end

  it "warns about English-only deprecates" do
    log = diagnostics_of(document(body: english_terms))
    expect(log).to include "deprecates term paddy has no Chinese counterpart"
  end

  it "warns about Chinese-only preferred" do
    log = diagnostics_of(document(body: chinese_terms))
    expect(log)
      .to include "preferred term XYZ paddy has no English counterpart"
  end

  it "warns about Chinese-only admitted" do
    log = diagnostics_of(document(body: chinese_terms))
    expect(log).to include "admitted term XYZ paddy has no English counterpart"
  end

  it "warns about Chinese-only deprecates" do
    log = diagnostics_of(document(body: chinese_terms))
    expect(log)
      .to include "deprecates term XYZ paddy has no English counterpart"
  end

  it "warns about no English title intro" do
    log = diagnostics_of(document(":title-intro-zh: Title"))
    expect(log).to include "No English Title Intro"
  end

  it "warns about no Chinese title intro" do
    log = diagnostics_of(document(":title-intro-en: Title"))
    expect(log).to include "No Chinese Title Intro"
  end

  it "warns about no English main title" do
    log = diagnostics_of(document(":title-main-zh: Title"))
    expect(log).to include "No English Title"
  end

  it "warns about no Chinese main title" do
    log = diagnostics_of(document(":title-main-en: Title"))
    expect(log).to include "No Chinese Title"
  end

  it "warns about no English title part" do
    log = diagnostics_of(document(":title-part-zh: Title"))
    expect(log).to include "No English Title Part"
  end

  it "warns about no Chinese title part" do
    log = diagnostics_of(document(":title-part-en: Title"))
    expect(log).to include "No Chinese Title Part"
  end

  it "warns about normative reference that is neither ISO nor GB" do
    log = diagnostics_of(normative_reference("IESO 121"))
    expect(log).to include "non-ISO/IEC reference is allowed as normative"
  end

  it "does not warn about normative reference that is GB" do
    log = diagnostics_of(normative_reference("GB/T 121"))
    expect(log).not_to include "non-ISO/IEC reference is allowed as normative"
  end
end
