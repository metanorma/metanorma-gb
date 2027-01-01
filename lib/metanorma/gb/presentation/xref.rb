module Metanorma
  module Gb
    module Presentation
    # GB/T 1.1—2020 ordered-list numbering by nesting level: a), 1), (1)
    # for levels 1-3. An explicit ol/@type still wins.
    class Counter < Metanorma::Presentation::XrefGen::Counter
      def listlabel(list, depth)
        return super unless @num

        case ol_type(list, depth)
        when :alphabet
          (96 + @num).chr(Encoding::UTF_8)
        when :alphabet_upper
          (64 + @num).chr(Encoding::UTF_8)
        else
          super
        end
      end

      def ol_type(list, depth)
        return list["type"].to_sym if list["type"]

        depth == 1 ? :alphabet : :arabic
      end
    end

    class Xref < Metanorma::Iso::Presentation::Xref
      LIST_NAMES = %w(ul ol).freeze

      def list_counter(num = 0, opts = {})
        Metanorma::Gb::Presentation::Counter.new(num, opts)
      end

      # Third-level arabic items are labelled (1), so cross-references to
      # them read (1) too (the presentation converter's ol_label_template
      # does the same for the item's own label).
      def list_item_value(entry, counter, depth, opts)
        bare, label = super
        # count ul and ol ancestors, as the presentation converter's
        # ol_label_template does, so xref and label agree
        (list_nesting_depth(entry) == 3 &&
          (entry.parent["type"] || "arabic") == "arabic") or
          return [bare, label]
        s = semx(entry, bare)
        [bare, label.sub(s, "#{delim_wrap('(')}#{s}")]
      end

      private

      def list_nesting_depth(elem)
        elem.ancestors.count { |a| LIST_NAMES.include?(a.name) }
      end
    end
  end
end
end
