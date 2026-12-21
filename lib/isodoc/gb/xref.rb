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
    end
  end
end
