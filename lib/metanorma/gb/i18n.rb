require "metanorma/iso/i18n"

module Metanorma
  module Gb
    class I18n < Metanorma::Iso::I18n
      def load_yaml1(lang, script)
        filename = lang == "en" ? "i18n-en.yaml" : "i18n-zh-Hans.yaml"
        y = YAML.load_file(File.join(__dir__, "i18n", filename))
        super.merge(y) do |key, inherited, local|
          key == "doctype_dict" && lang == "en" ? inherited.merge(local) : local
        end
      end
    end
  end
end
