# frozen_string_literal: true

module Static
  class MapLinksValidator < ActiveModel::EachValidator
    def validate_each(venue, attribute, _maps)
      venue.places.each do |place|
        validate_missing(venue, attribute, place)
        validate_misplaced(venue, attribute, place)
      end
    end

    def fix(venue)
      venue.complete_map_links
    end

    private

    def validate_missing(venue, attribute, place)
      missing = place.missing_providers
      return if missing.empty?

      hint = place.coordinates ? " Run `bin/rails validate:fix` to add them from the coordinates." : ""

      venue.errors.add(attribute, %(of "#{place.name}" is missing #{missing.to_sentence}, map links need all of #{MapLinks::PROVIDERS.to_sentence}.#{hint}), at: place.maps_selector)
    end

    def validate_misplaced(venue, attribute, place)
      place.misplaced_links.each do |provider, distance|
        venue.errors.add(attribute, %(of "#{place.name}" links #{provider} to a place #{distance} m away from the coordinates, check which of the two is right.), at: "#{place.maps_selector}.#{provider}")
      end
    end
  end
end
