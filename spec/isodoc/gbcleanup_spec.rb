require "spec_helper"
require "isodoc/gb/cleanup"

RSpec.describe IsoDoc::Gb do
  it "omits shared and Chinese standard prefixes but keeps other identifiers" do
    cleanup = Metanorma::Gb::Cleanup.allocate
    prefixes = ["ISO", "Chinese Standard", "GB"]
    expect(prefixes.select { |prefix| cleanup.omit_docid_prefix(prefix) })
      .to eq(["ISO", "Chinese Standard"])
  end

  it "cleans up titles" do
    labels = IsoDoc::Gb::I18n.new("zh", "Hans")
    gbc = IsoDoc::Gb::Cleanup.new("Hans", labels.deprecated)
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
    labels = IsoDoc::Gb::I18n.new("en", "Latn")
    gbc = IsoDoc::Gb::Cleanup.new("Latn", labels.deprecated)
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
end
