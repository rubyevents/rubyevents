# frozen_string_literal: true

module Static
  class Venue < Yerba::Record::Base
    class Place
      MAX_LINK_DISTANCE_IN_METERS = 500

      attr_reader :node

      def initialize(node)
        @node = node
      end

      def name
        node.value_at("name").to_s
      end

      def coordinates
        pair = node.value_at("coordinates").to_h.values_at("latitude", "longitude")

        pair if pair.all? { |value| value.is_a?(Numeric) && value.to_f.finite? } && !pair.all?(&:zero?)
      end

      def maps_selector
        [node.selector, "maps"].compact_blank.join(".")
      end

      def maps
        node.value_at("maps").to_h.slice(*MapLinks::PROVIDERS).compact_blank
      end

      def missing_providers
        maps.empty? ? [] : MapLinks::PROVIDERS - maps.keys
      end

      def misplaced_links
        maps.transform_values { |url| distance_to(url) }.compact.select { |_provider, distance| distance > MAX_LINK_DISTANCE_IN_METERS }
      end

      def distance_to(url)
        target = MapLinks.coordinates(url)

        (Geocoder::Calculations.distance_between(coordinates, target, units: :km) * 1000).round if coordinates && target
      end

      def complete_map_links
        return false unless coordinates

        write_links(missing_providers)
      end

      def sync_map_links(original)
        return false unless coordinates

        providers = if coordinates == original&.coordinates
          missing_providers
        else
          MapLinks::PROVIDERS.select { |provider| maps[provider].nil? || maps[provider] == original&.maps&.[](provider) }
        end

        write_links(providers)
      end

      private

      def write_links(providers)
        return false if providers.empty?

        latitude, longitude = coordinates
        links = MapLinks.for(name: name, latitude: latitude, longitude: longitude).slice(*providers)

        if node.value_at("maps").present?
          links.each { |provider, url| node["maps"][provider] = url }
        elsif node.key?("maps")
          node["maps"] = links
        else
          node.insert("maps", links, after: "coordinates")
        end

        true
      end
    end
  end
end
