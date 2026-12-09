require "spec_helper"
require "tmpdir"

RSpec.describe Set2025::DocxSections do
  let(:template) do
    File.expand_path(
      "../../../reference-docs/gb-set2025/templates/国家标准_GB-T.dotx",
      __dir__,
    )
  end
  let(:sections) { described_class.new(template).sections }
  let(:body) { sections.last }

  it "returns two sections" do
    expect(sections.size).to eq 2
  end

  it "reads the title page flag per section" do
    expect(sections.map(&:title_page)).to eq [true, false]
  end

  it "reads the page number restart of the body section" do
    expect(body.page_number_type).to eq(start: "1")
  end

  it "reads the margins" do
    expect(body.margins).to include(top: 1928, left: 1134, gutter: 284)
  end

  it "resolves header references to their parts" do
    expect(body.headers["default"].target).to eq "word/header5.xml"
  end

  it "resolves footer references to their parts" do
    expect(body.footers["default"].target).to eq "word/footer4.xml"
  end

  it "finds STYLEREF in the body header" do
    expect(body.header_fields)
      .to include(a_string_matching(/\ASTYLEREF 标准文件_文件编号\b/))
  end

  it "finds PAGE in the body footer" do
    expect(body.footer_fields).to include(a_string_matching(/\APAGE\b/))
  end

  context "with a synthetic package" do
    def synthetic_package(title_pg, header_body, target = "header1.xml")
      File.join(Dir.mktmpdir, "synthetic.docx").tap do |file|
        Zip::OutputStream.open(file) do |zip|
          synthetic_parts(title_pg, header_body, target).each do |name, xml|
            zip.put_next_entry(name)
            zip.write xml
          end
        end
      end
    end

    def synthetic_parts(title_pg, header_body, target)
      base = "http://schemas.openxmlformats.org"
      ns = %(xmlns:w="#{base}/wordprocessingml/2006/main" ) +
        %(xmlns:r="#{base}/officeDocument/2006/relationships")
      rels = "http://schemas.openxmlformats.org/package/2006/relationships"
      {
        "word/document.xml" =>
          "<w:document #{ns}><w:body><w:sectPr>" \
          '<w:headerReference w:type="default" r:id="rId1"/>' \
          "#{title_pg}</w:sectPr></w:body></w:document>",
        "word/_rels/document.xml.rels" =>
          %(<Relationships xmlns="#{rels}">) +
            %(<Relationship Id="rId1" Type="header" Target="#{target}"/>) \
            "</Relationships>",
        "word/header1.xml" => "<w:hdr #{ns}><w:p>#{header_body}</w:p></w:hdr>",
      }
    end

    let(:title_pg) { "" }
    let(:header_body) { "" }

    def synthetic
      described_class.new(synthetic_package(title_pg, header_body))
        .sections.first
    end

    context "with a tracked change to the section properties" do
      let(:title_pg) do
        <<~XML
          <w:titlePg/>
          <w:sectPrChange w:id="1" w:author="a">
            <w:sectPr/>
          </w:sectPrChange>
        XML
      end

      it "reads only the current section properties" do
        path = synthetic_package(title_pg, header_body)
        sections = described_class.new(path).sections
        expect(sections.map(&:title_page)).to eq [true]
      end
    end

    context "when a relationship target is an absolute part name" do
      let(:header_body) { '<w:fldSimple w:instr=" PAGE "/>' }

      it "resolves the part from the package root and reads its fields" do
        path = synthetic_package(title_pg, header_body, "/word/header1.xml")
        section = described_class.new(path).sections.first
        expect(section.headers["default"])
          .to have_attributes(target: "word/header1.xml", fields: ["PAGE"])
      end
    end

    context "when an instruction is split across runs" do
      let(:header_body) do
        <<~XML
          <w:r><w:fldChar w:fldCharType="begin"/></w:r>
          <w:r><w:instrText xml:space="preserve"> STYLEREF  标准文件_</w:instrText></w:r>
          <w:r><w:instrText>文件编号 </w:instrText></w:r>
          <w:r><w:instrText xml:space="preserve"> \\* MERGEFORMAT </w:instrText></w:r>
          <w:r><w:fldChar w:fldCharType="separate"/></w:r>
          <w:r><w:t>GB/T 1</w:t></w:r>
          <w:r><w:fldChar w:fldCharType="end"/></w:r>
          <w:fldSimple w:instr=" PAGE "/>
        XML
      end

      it "joins the fragments into one instruction" do
        expect(synthetic.header_fields)
          .to eq ["STYLEREF 标准文件_文件编号 \\* MERGEFORMAT", "PAGE"]
      end
    end

    context "when fields are nested" do
      let(:header_body) do
        <<~XML
          <w:r><w:fldChar w:fldCharType="begin"/></w:r>
          <w:r><w:instrText> IF </w:instrText></w:r>
          <w:r><w:fldChar w:fldCharType="begin"/></w:r>
          <w:r><w:instrText> PAGE </w:instrText></w:r>
          <w:r><w:fldChar w:fldCharType="end"/></w:r>
          <w:r><w:instrText> = 1 </w:instrText></w:r>
          <w:r><w:fldChar w:fldCharType="end"/></w:r>
        XML
      end

      it "keeps outer and inner instructions apart" do
        expect(synthetic.header_fields).to eq ["IF = 1", "PAGE"]
      end
    end

    context "when titlePg is explicitly off" do
      let(:title_pg) { %(<w:titlePg w:val="0"/>) }

      it "reports the title page as off" do
        expect(synthetic.title_page).to be false
      end
    end

    context "when titlePg has val false" do
      let(:title_pg) { %(<w:titlePg w:val="false"/>) }

      it "reports the title page as off" do
        expect(synthetic.title_page).to be false
      end
    end

    context "when titlePg is present without a value" do
      let(:title_pg) { "<w:titlePg/>" }

      it "reports the title page as on" do
        expect(synthetic.title_page).to be true
      end
    end
  end
end
