module IsoDoc
  module Gb
    # GB/T 1.1—2020 ordered-list numbering by nesting level: a), 1), (1)
    # for levels 1-3. An explicit ol/@type still wins.
    class Counter < IsoDoc::XrefGen::Counter
      def ol_type(list, depth)
        return list["type"].to_sym if list["type"]

        depth == 1 ? :alphabet : :arabic
      end
    end

    class Xref < IsoDoc::Iso::Xref
      def list_counter(num = 0, opts = {})
        IsoDoc::Gb::Counter.new(num, opts)
      end

      # Third-level arabic items are labelled (1), so cross-references to
      # them read (1) too (the presentation converter's ol_label_template
      # does the same for the item's own label).
      def list_item_value(entry, counter, depth, opts)
        bare, label = super
        (depth == 3 && (entry.parent["type"] || "arabic") == "arabic") or
          return [bare, label]
        s = semx(entry, bare)
        [bare, label.sub(s, "#{delim_wrap('(')}#{s}")]
      end
    end
  end
end
