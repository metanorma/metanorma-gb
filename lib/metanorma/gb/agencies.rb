# frozen_string_literal: true

require "gb_agencies"
require "metanorma/gb/scopes"

module Metanorma
  module Gb
    # gb-agencies under this flavour's scope names: 团体标准 are the
    # group scope here, and gb-agencies still names them by their
    # earlier spelling.
    class Agencies < GbAgencies::Agencies
      def standard_class(scope, prefix, mandate)
        super(Scopes.agencies(scope), prefix, mandate)
      end

      def standard_agency(scope, prefix, mandate)
        super(Scopes.agencies(scope), prefix, mandate)
      end

      def standard_agency1(scope, prefix, mandate)
        super(Scopes.agencies(scope), prefix, mandate)
      end

      def docidentifier(scope, prefix, mandate, docyear, docnum)
        super(Scopes.agencies(scope), prefix, mandate, docyear, docnum)
      end

      def gbtype_validate(scope, prefix)
        super(Scopes.agencies(scope), prefix)
      end
    end
  end
end
