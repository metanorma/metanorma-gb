# frozen_string_literal: true

module Metanorma
  module Gb
    module Docx
      # Populate the legacy Word form fields in the shipped SET 2025 covers.
      class CoverForm
        def initialize(fields)
          @values = form_values(fields)
          @values["c1"] = fields["prefix"].to_s.sub(%r{\A[QT]/}, "")
          set_identifier(fields["identifier"].to_s)
          set_date("PLSH_DATE", fields["date-issued"])
          set_date("CROT_DATE", fields["date-implemented"])
        end

        def fill(body)
          body.xpath(".//w:p[w:r/w:fldChar/w:ffData]").each do |paragraph|
            fill_paragraph(paragraph)
          end
        end

        private

        def form_values(fields)
          {
            "ICS" => fields["ics"].to_s.delete_prefix("ICS "),
            "CSDN" => fields["ccs"].to_s.delete_prefix("CCS "),
            "CSTD_NAME" => fields["title"],
            "ESTD_NAME" => fields["title[@language=en]"],
            "OSTD_CODE" => fields["identifier-replaces"],
            "IN_STD_CODE" => fields["conformity"],
            "fm" => fields["issuer"],
            "c2" => fields["kind"],
          }
        end

        def set_identifier(identifier)
          prefix, number = identifier.split(/\s+/, 2)
          @values["文字1"] = prefix
          @values["NSTD_CODE_F"], @values["NSTD_CODE_B"] = number.to_s.split(
            "—", 2
          )
        end

        def set_date(name, date)
          parts = date.to_s.split.first.to_s.split("-")
          %w[Y M D].each_with_index do |key, i|
            @values["#{name}_#{key}"] = parts[i]
          end
        end

        def fill_paragraph(paragraph)
          first = paragraph.at_xpath(".//w:ffData/w:name/@w:val").value
          # The bibliography supplies the complete prefix and kind, including
          # any fixed text surrounding the editable part of those fields.
          clear_text(paragraph, first)
          paragraph.xpath(".//w:ffData").each do |field|
            name = field.at_xpath("w:name/@w:val").value
            fill_field(field, @values[name].to_s)
          end
        end

        def clear_text(paragraph, name)
          return unless replace_line?(name)

          paragraph.xpath(".//w:t").each do |text|
            next if name == "文字1" && identifier_separator?(text.text)

            text.content = ""
          end
        end

        def replace_line?(name)
          %w[文字1 c2 OSTD_CODE].include?(name) ||
            (name.end_with?("_Y") && !@values[name])
        end

        def identifier_separator?(text)
          text == " " || (text == "—" && @values["NSTD_CODE_B"])
        end

        def fill_field(field, value)
          default = field.at_xpath("w:textInput/w:default")
          default["w:val"] = value if default
          result_texts(field).each_with_index do |text, i|
            text.content = i.zero? ? value : ""
          end
        end

        # Word may split a cached form result over several text runs.
        def result_texts(field)
          separator = field.at_xpath("following::w:fldChar[1]")
          runs = separator.parent.xpath("following-sibling::w:r")
            .take_while { |run| !run.at_xpath("w:fldChar") }
          runs.flat_map { |run| run.xpath("w:t").to_a }
        end
      end
    end
  end
end
