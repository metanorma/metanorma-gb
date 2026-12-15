require "spec_helper"
require "tmpdir"

RSpec.describe "tmp inspect" do # rubocop:disable all
  it "dumps" do
    x = <<~XML
      <metanorma xmlns="https://www.metanorma.org/ns/standoc" type="semantic" flavor="gb"><bibdata type="standard"><title type="title-main" language="en">T</title><docidentifier type="gb">GB/T 1</docidentifier><docnumber>1</docnumber><language>en</language><script>Latn</script><status><stage abbreviation="PRF">60</stage></status><ext><doctype>standard</doctype><gbtype><gbscope>national</gbscope><gbprefix>GB</gbprefix><gbmandate>recommended</gbmandate></gbtype></ext></bibdata><preface><foreword id="fwd"><title>Foreword</title><p id="d0">AAA line</p></foreword></preface><sections><clause id="scope" type="scope"><title>Scope</title><p id="s">Text.</p></clause></sections></metanorma>
    XML
    pres = IsoDoc::Gb::PresentationXMLConvert.new({}).convert("t", x, true)
    Dir.mktmpdir do |d|
      f = File.join(d, "t")
      IsoDoc::Gb::WordConvert.new({}).convert(f, pres, false)
      h = File.read("#{f}.doc")
      i = h.index("AAA line")
      File.write("word_dump.txt", h[[i - 700, 0].max, 900])
    end
  end
end
