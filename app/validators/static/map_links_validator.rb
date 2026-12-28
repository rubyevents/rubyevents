# frozen_string_literal: true

module Static
  class MapLinksValidator < ActiveModel::EachValidator
    def validate_each(venue, attribute, _maps)
      venue.places.each do |place|
        missing = place.missing_providers
        next if missing.empty?

        hint = place.coordinates ? " Run `bin/rails validate:fix` to add them from the coordinates." : ""

        venue.errors.add(attribute, %(of "#{place.name}" is missing #{missing.to_sentence}, map links need all of #{MapLinks::PROVIDERS.to_sentence}.#{hint}), at: place.maps_selector)
      end
    end

    def fix(venue)
      venue.complete_map_links
    end
  end
end
