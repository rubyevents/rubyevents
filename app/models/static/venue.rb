# frozen_string_literal: true

module Static
  class Venue < Yerba::Record::Base
    self.path = "data/*parent_path/:series_id/:event_id/venue.yml"
    self.skipped_beside = "series.yml"

    schema VenueSchema

    identified_by within: :event_id

    belongs_to :event
    has_one :series, through: :event

    validates :maps, "static/map_links": true

    def save!(**options)
      sync_map_links

      super
    end

    def places
      return [] unless document&.map?

      sequence = document["locations"]
      nodes = sequence.is_a?(Yerba::Sequence) ? Array.new(sequence.length) { |index| sequence[index] } : []

      [document.root, *nodes].map { |node| Place.new(node) }
    end

    def complete_map_links
      places.count(&:complete_map_links).tap { |changed| reset_attributes_cache! if changed.positive? }
    end

    private

    def sync_map_links
      originals = places_on_disk

      synced = places.each_with_index.select do |place, index|
        original = index.zero? ? originals.first : original_location(place, index, originals)

        place.sync_map_links(original)
      end

      reset_attributes_cache! if synced.any?
    end

    def original_location(place, index, originals)
      originals.drop(1).find { |original| original.name == place.name } || originals[index]
    end

    def places_on_disk
      return [] if new_record? || !File.exist?(file_path.to_s)

      self.class.parse(File.read(file_path), path: file_path).first&.places.to_a
    end
  end
end
