# frozen_string_literal: true

require "relaton/render"

module Metanorma
  module Gb
    # GB/T 7714—2015 data elements extending the ISO 690 vocabulary of
    # the relaton-render engine; the renderer takes them as its element
    # map.
    module GbElements
      # A truncated creator list closes on a comma before 等 ("张三, 李四,
      # 王五, 等")
      class GbCreator < ::Relaton::Render::Iso690::Elements::Creator
        def etal_suffix
          ", #{@i18n.label('others')}"
        end
      end

      # 卷(期): 页码 ("57(5): 10-15"); a page locality alone ("29")
      class GbExtent < ::Relaton::Render::Iso690::Elements::Extent
        def render
          [numeration, page_range].reject(&:empty?).join(": ")
        end

        private

        def numeration
          volume = unit_value("volume")
          issue = unit_value("issue")
          return "" if volume.empty? && issue.empty?

          "#{volume}#{issue}"
        end

        def unit_value(type)
          loc = localities.find { |l| l.type == type } or return ""
          value = loc.reference_from.to_s
          value.empty? ? "" : unit(type, value)
        end
      end

      # The access date stands in brackets alone ("[2020-01-01]"), as
      # written on the item
      class GbAccess < ::Relaton::Render::Iso690::Elements::Access
        def present?
          !raw_date.empty?
        end

        def render
          "[#{raw_date}]"
        end

        private

        def raw_date
          d = Array(@model.date).find { |x| x.type == "accessed" } or return ""
          (d.at || d.from || d.to).to_s
        end
      end
      ELEMENTS = {
        creator: GbCreator,
        extent: GbExtent,
        access: GbAccess,
      }.freeze
    end
  end
end
