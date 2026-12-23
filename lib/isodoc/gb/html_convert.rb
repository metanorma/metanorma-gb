require_relative "base_convert"
require_relative "init"
require "isodoc"

module IsoDoc
  module Gb
    # Minimal converter instance handed to Xref as its helper class
    # (clause ids, i18n, bibrender). It does not generate any output.
    class HtmlConvert < IsoDoc::HtmlConvert
      def initialize(options)
        @common = IsoDoc::Gb::Common.new(options)
        @standardclassimg = options[:standardclassimg]
        @libdir = File.dirname(__FILE__)
        super
        @lang = "zh"
        @script = "Hans"
      end

      include BaseConvert
      include Init
    end
  end
end
