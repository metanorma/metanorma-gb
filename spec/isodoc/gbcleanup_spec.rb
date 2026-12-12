require "spec_helper"
require "fileutils"
require "tmpdir"

RSpec.describe IsoDoc::Gb do

  it "cleans up titles" do
    gbc = IsoDoc::Gb::WordConvert.new({})
    docxml, filename, dir = gbc.convert_init(<<~"INPUT", "test", true)
    <gb-standard xmlns="http://riboseinc.com/gbstandard">
<bibdata>
<script>Hans</script>
</bibdata>
</gb-standard>
    INPUT
    expect(gbc.cleanup(Nokogiri::XML(<<~"INPUT")).to_s).to be_xml_equivalent_to <<~"OUTPUT"
    <html>
    <body>
        <p class="zzContents">Text</p>
        <p class="ForewordTitle">Text</p>
        <p class="IntroTitle">Text</p>
        <h1 class="Annex">Text<br/>Text2</h1>
    </body>
    </html>
    INPUT
<?xml version="1.0"?>
<html>
<body>
    <p class="zzContents">T&#xA0;&#xA0;e&#xA0;&#xA0;x&#xA0;&#xA0;t</p>
    <p class="ForewordTitle">T&#xA0;&#xA0;e&#xA0;&#xA0;x&#xA0;&#xA0;t</p>
    <p class="IntroTitle">T&#xA0;&#xA0;e&#xA0;&#xA0;x&#xA0;&#xA0;t</p>
    <h1 class="Annex">T&#xA0;&#xA0;e&#xA0;&#xA0;x&#xA0;&#xA0;t<br/>Text2</h1>
</body>
</html>
    OUTPUT
  end

  it "cleans up terms" do
    gbc = IsoDoc::Gb::WordConvert.new({})
    docxml, filename, dir = gbc.convert_init(<<~"INPUT", "test", true)
    <gb-standard xmlns="http://riboseinc.com/gbstandard">
<bibdata>
<language>en</language>
<script>Latn</script>
</bibdata>
</gb-standard>
    INPUT
    expect(gbc.cleanup(Nokogiri::XML(<<~"INPUT")).to_s).to be_xml_equivalent_to <<~"OUTPUT"
    <html>
    <body>
        <p class="Terms" lang="zh">Text</p>
        <p class="Terms" lang="en">Text2</p>
        <p class="AltTerms" lang="zh">Text</p>
        <p class="AltTerms" lang="en">Text2</p>
        <p class="DeprecatedTerms" lang="zh">DEPRECATED: Text</p>
        <p class="DeprecatedTerms" lang="en">DEPRECATED: Text2</p>
    </body>
    </html>
    INPUT
<?xml version="1.0"?>
<html>
<body>
    <p class="Terms" lang="zh">Text</p>
    <p class="Terms" lang="en">Text2</p>

    <p class="AltTerms" lang="zh">Text&#x3000;Text2</p>
    
    <p class="DeprecatedTerms" lang="zh">DEPRECATED: Text&#x3000;Text2</p>
    
</body>
</html>
    OUTPUT
  end

    it "populates Word ToC" do
    FileUtils.rm_f "test.doc"
    templates = File.expand_path("../../lib/isodoc/gb/html", __dir__)
    IsoDoc::Gb::WordConvert.new(
      wordstylesheet: File.join(templates, "wordstyle.scss"),
      wordintropage: File.join(templates, "word_gb_intro.html"),
    ).convert("test", <<~INPUT, false)
        <gb-standard xmlns="http://riboseinc.com/gbstandard">
                                   <bibdata> <language>en</language> <script>Latn</script> </bibdata>
        <sections>
               <clause id="A" inline-header="false" obligation="normative"><title>1.<tab/>Clause 4</title>
<clause id="N" inline-header="false" obligation="normative">

         <title>1.1.<tab/>Introduction<bookmark id="Q"/> to this<fn reference="1">
  <p id="_ff27c067-2785-4551-96cf-0a73530ff1e6">Formerly denoted as 15 % (m/m).</p>
</fn></title>
       </clause>
       <clause id="O" inline-header="false" obligation="normative">
         <title>1.2.<tab/>Clause 4.2</title>
         <p>A<fn reference="1">
  <p id="_ff27c067-2785-4551-96cf-0a73530ff1e6">Formerly denoted as 15 % (m/m).</p>
</fn></p>
       </clause></clause>
        </sections>
        </gb-standard>
    INPUT
    word = File.read("test.doc", encoding: "utf-8").sub(/^.*<div class="WordSection2">/m, '<div class="WordSection2">').
      sub(%r{<p class="MsoNormal">\s*<br clear="all" class="section"/>\s*</p>\s*<div class="WordSection3">.*$}m, "")
    expect(word.gsub(/_Toc\d\d+/, "_Toc")).to be_xml_equivalent_to <<~'OUTPUT'
<div class="WordSection2"><p class="MsoNormal"></p>zzContents style='margin-top:0cm'&gt;Contents<p class="MsoNormal">&#xA0;</p></div>
    
OUTPUT
    end
end
