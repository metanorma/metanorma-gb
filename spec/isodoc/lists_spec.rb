require "spec_helper"

RSpec.describe Metanorma::Gb::Presentation::XMLConvert do # rubocop:disable RSpec/SpecFilePathFormat
  def presentation(list)
    xml = <<~XML
      <gb-standard xmlns="https://www.metanorma.org/ns/standoc" type="semantic">
        <bibdata><language>zh</language><script>Hans</script></bibdata>
        <sections><clause id="A" obligation="normative"><title>范围</title>
          #{list}
        </clause></sections>
      </gb-standard>
    XML
    out = Nokogiri::XML(described_class.new({}).convert("test", xml, true))
    out.remove_namespaces!
    out
  end

  def ol(type = nil)
    t = type ? %( type="#{type}") : ""
    <<~XML
      <ol id="o1"#{t}><li id="l1"><p>one</p>
        <ol id="o2"><li id="l2"><p>two</p>
          <ol id="o3"><li id="l3"><p>three</p></li></ol>
        </li></ol>
      </li></ol>
    XML
  end

  def ul
    <<~XML
      <ul id="u1"><li id="m1"><p>one</p>
        <ul id="u2"><li id="m2"><p>two</p>
          <ul id="u3"><li id="m3"><p>three</p></li></ul>
        </li></ul>
      </li></ul>
    XML
  end

  def label_of(out, id)
    out.at("//li[@id='#{id}']/fmt-name").text
  end

  it "labels nested ordered lists a), 1), (1)" do
    out = presentation(ol)
    expect(%w(l1 l2 l3).map { |i| label_of(out, i) }).to eq ["a)", "1)", "(1)"]
  end

  it "cross-references a third-level ordered item as (1), like its label" do
    xml = ol.sub("<p>one</p>", '<p>one <xref target="l3"/></p>')
    out = presentation(xml)
    expect(out.at("//fmt-xref[@target='l3']").text.gsub(/\s+/, ""))
      .to eq "a)1)(1)"
  end

  def ol_under_ul
    presentation(<<~XML)
      <ul id="u1"><li id="m1"><ol id="o2"><li id="l2"><ol id="o3">
        <li id="l3"><p>x <xref target="l3"/></p></li>
      </ol></li></ol></li></ul>
    XML
  end

  it "labels an ordered item two levels under a ul as (1)" do
    expect(label_of(ol_under_ul, "l3")).to eq "(1)"
  end

  it "formats the xref like the label for an ordered item under a ul" do
    expect(ol_under_ul.at("//fmt-xref[@target='l3']").text.strip)
      .to end_with "(1)"
  end

  it "keeps first- and second-level ordered xrefs as n)" do
    xml = ol.sub("<p>one</p>",
                 '<p>one <xref target="l1"/> <xref target="l2"/></p>')
    out = presentation(xml)
    expect(%w(l1 l2).map { |i| out.at("//fmt-xref[@target='#{i}']").text })
      .to eq ["a)", "a) 1)"]
  end

  it "types nested ordered lists alphabet, arabic, arabic" do
    out = presentation(ol)
    expect(%w(o1 o2 o3).map { |i| out.at("//ol[@id='#{i}']")["type"] })
      .to eq %w(alphabet arabic arabic)
  end

  it "lets an explicit ol type win" do
    out = presentation(ol("roman"))
    expect(out.at("//ol[@id='o1']")["type"]).to eq "roman"
  end

  it "labels nested unordered lists ——, no marker, ●" do
    out = presentation(ul)
    expect(%w(m1 m2 m3).map { |i| label_of(out, i) })
      .to eq ["——", "", "●"]
  end
end
