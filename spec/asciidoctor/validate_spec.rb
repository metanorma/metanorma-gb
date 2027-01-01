require "spec_helper"

RSpec.describe Metanorma::Gb::Converter do

# Metanorma writes the validation log as <basename>.diagnostics.json;
# compare on the message text of every diagnostic.
def err_html
  JSON.parse(File.read("test.diagnostics.json"))
    .fetch("diagnostics").map { |d| d["message"] }.join("\n")
end
  context "when xref_error.adoc compilation" do
    around do |example|
      FileUtils.rm_f "spec/assets/xref_error.diagnostics.json"
      example.run
      Dir["spec/assets/xref_error*"].each do |file|
        next if file.match?(/adoc$/)

        FileUtils.rm_f(file)
      end
    end

    it "generates error file" do
      # the unresolved xref aborts the build; RSpec does not rescue
      # SystemExit, which would end the whole run here
      expect do
        expect do
          Metanorma::Compile
            .new
            .compile("spec/assets/xref_error.adoc", type: "gb",
                     install_fonts: false)
        end.to raise_error(SystemExit, /Unresolved cross-reference/)
      end.to(change { File.exist?("spec/assets/xref_error.diagnostics.json") }
              .from(false).to(true))
    end
  end

it  "Warns of illegal doctype" do
  FileUtils.rm_f "test.diagnostics.json"
    Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :no-isobib:
  :mandate: heaven
  :doctype: pizza

  text
  INPUT
  expect(err_html).to include "heaven is not a recognised document type"
end

context "with a drafting explanation" do
  let(:input) do
    <<~INPUT
      = Document title
      Author
      :docfile: test.adoc
      :nodoc:
      :no-isobib:
      :doctype: drafting-explanation
      :mandate: recommended

      text
    INPUT
  end

  it "does not warn about the document type" do
    FileUtils.rm_f "test.diagnostics.json"
    Asciidoctor.convert(input, backend: :gb, header_footer: true)
    expect(err_html).not_to include "is not a recognised document type"
  end
end

it  "Warns of illegal script" do
  FileUtils.rm_f "test.diagnostics.json"
    Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :no-isobib:
  :script: pizza

  text
  INPUT
  expect(err_html).to include "pizza is not a recognised script"
end

it "does not warn when missing scope but scope inferred from prefix" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
    = Document title
    Author
    :docfile: test.adoc
    :mandate: guide
    :prefix: T/BBB
    :nodoc:

    INPUT
  expect(err_html).not_to include "GB: no scope supplied, defaulting to National"
end

it "warns when missing scope and scope not inferred from prefix" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
    = Document title
    Author
    :docfile: test.adoc
    :mandate: guide
    :prefix: K/BBB
    :nodoc:

    INPUT
  expect(err_html).to include "GB: no scope supplied, defaulting to National"
end

it "warns when missing prefix" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
    = Document title
    Author
    :docfile: test.adoc
    :mandate: guide
    :nodoc:

    INPUT
  expect(err_html).to include "GB: no prefix supplied, defaulting to GB"
end

it "warns when missing mandate" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
    = Document title
    Author
    :docfile: test.adoc
    :nodoc:

    INPUT
  expect(err_html).to include "GB: no mandate supplied, defaulting to mandatory"
end

it "warns when missing topic" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
    = Document title
    Author
    :docfile: test.adoc
    :mandate: guide
    :nodoc:

    INPUT
  expect(err_html).to include "GB: no topic supplied, defaulting to basic"
end

it "GB references is not a Non-ISO reference in Normative References" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  #{VALIDATING_BLANK_HDR}

  [bibliography]
  == Normative References
  * [[[XYZ,NY 121]]] _Standard_
  INPUT
  expect(err_html).not_to include "non-ISO/IEC reference is allowed as normative"
end

it "warns about an unrecognised scope" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :scope: regional
  :prefix: XX

  INPUT
  expect(err_html).to include "regional is not a recognised scope"
end

it "warns about improper group standard prefix" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :scope: group
  :prefix: ABCDEFG

  INPUT
  expect(err_html).to include "is improperly formatted for group standards"
end

it "warns about improper enterprise standard prefix" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :scope: enterprise
  :prefix: AbCD

  INPUT
  expect(err_html).to include "is improperly formatted for enterprise standards"
end

it "warns about improper sector standard prefix" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :scope: sector
  :prefix: GJB

  INPUT
  expect(err_html).to include "is not a legal sector standard prefix"
end

it "warns about improper local standard prefix" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :scope: local
  :prefix: GJB

  INPUT
  expect(err_html).to include "is not a legal local standard prefix"
end

it "warns about improper national standard prefix" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :scope: national
  :prefix: NY

  INPUT
  expect(err_html).to include "is not a legal national standard prefix"
end

it "warns about no issuer for enterprise standard" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :scope: enterprise
  :prefix: ABC

  INPUT
  expect(err_html).to include "No issuer provided for enterprise standard"
end

it "warns about English-only preferred" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:

  == Terms and Definitions

  === paddy
  [alt]#paddy#
  [deprecated]#paddy#

  INPUT
  expect(err_html).to include "preferred term paddy has no Chinese counterpart"
end

it "warns about English-only admitted" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:

  == Terms and Definitions

  === paddy
  [alt]#paddy#
  [deprecated]#paddy#

  INPUT
  expect(err_html).to include "admitted term paddy has no Chinese counterpart"
end

it "warns about English-only deprecates" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:

  == Terms and Definitions

  === paddy
  [alt]#paddy#
  [deprecated]#paddy#

  INPUT
  expect(err_html).to include "deprecates term paddy has no Chinese counterpart"
end


it "warns about Chinese-only preferred" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:

  == Terms and Definitions

  === [zh]#XYZ paddy#
  alt:[[zh]#XYZ paddy#]
  deprecated:[[zh]#XYZ paddy#]

  INPUT
  expect(err_html).to include "preferred term XYZ paddy has no English counterpart"
end

it "warns about Chinese-only admitted" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:

  == Terms and Definitions

  === [zh]#XYZ paddy#
  alt:[[zh]#XYZ paddy#]
  deprecated:[[zh]#XYZ paddy#]

  INPUT
  expect(err_html).to include "admitted term XYZ paddy has no English counterpart"
end

it "warns about Chinese-only deprecates" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:

  == Terms and Definitions

  === [zh]#XYZ paddy#
  alt:[[zh]#XYZ paddy#]
  deprecated:[[zh]#XYZ paddy#]

  INPUT
  expect(err_html).to include "deprecates term XYZ paddy has no English counterpart"
end

it "does not warn about a bilingual designation" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:

  == Terms and Definitions

  === 测量值 Measurement value
  [alt]#测量值 Measurement value#
  [deprecated]#测量值 Measurement value#

  INPUT
  expect(err_html).not_to include "has no Chinese counterpart"
  expect(err_html).not_to include "has no English counterpart"
end

it "warns about no English title intro" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :title-intro-zh: Title

  INPUT
  expect(err_html).to include "No English Title Intro"
end

it "warns about no Chinese title intro" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :title-intro-en: Title

  INPUT
  expect(err_html).to include "No Chinese Title Intro"
end

it "warns about no English main title" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :title-main-zh: Title

  INPUT
  expect(err_html).to include "No English Title"
end

it "warns about no Chinese main title" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :title-main-en: Title

  INPUT
  expect(err_html).to include "No Chinese Title"
end

it "warns about no English title part" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :title-part-zh: Title

  INPUT
  expect(err_html).to include "No English Title Part"
end

it "warns about no Chinese title part" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  = Document title
  Author
  :docfile: test.adoc
  :nodoc:
  :title-part-en: Title

  INPUT
  expect(err_html).to include "No Chinese Title Part"
end

it "warns about normative reference that is neither ISO nor GB" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  #{VALIDATING_BLANK_HDR}

  [bibliography]
  == Normative References
  * [[[XYZ,IESO 121]]] _Standard_

  INPUT
  expect(err_html).to include "non-ISO/IEC reference is allowed as normative"
end

it "does not warn about normative reference that is GB" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  #{VALIDATING_BLANK_HDR}

  [bibliography]
  == Normative References
  * [[[XYZ,GB/T 121]]] _Standard_

  INPUT
  expect(err_html).not_to include "non-ISO/IEC reference is allowed as normative"
end

it "does not run the ISO House Style text lints on GB text" do
  FileUtils.rm_f "test.diagnostics.json"
  Asciidoctor.convert(<<~"INPUT", backend: :gb, header_footer: true)
  #{VALIDATING_BLANK_HDR}

  == Clause

  The digest is 3F 78cd and the rate is 50%.
  INPUT
  expect(err_html).not_to include "no space between number and SI unit"
  expect(err_html).not_to include "no space before percent sign"
end

end
