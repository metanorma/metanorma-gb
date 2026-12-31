require "asciidoctor" unless defined? Asciidoctor::Converter
require_relative "metanorma/gb/converter"
require_relative "metanorma/gb/version"
require_relative "metanorma/gb/presentation/common"
require_relative "metanorma/gb/pdf_convert"
require_relative "metanorma/gb/presentation/presentation_xml_convert"

if defined? Metanorma
  require_relative "metanorma/gb"
  Metanorma::Registry.instance.register(Metanorma::Gb::Processor)
end
