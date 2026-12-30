# frozen_string_literal: true

module Static
  class Venue < Yerba::Record::Base
    self.path = "data/*parent_path/:series_id/:event_id/venue.yml"
    self.skipped_beside = "series.yml"

    schema do
      string :name, description: "Name of the venue"
      string :description, description: "Description of the venue", required: false
      string :instructions, description: "Instructions for getting to the venue", required: false
      string :url, description: "Venue website URL", required: false

      object :address, of: AddressSchema, description: "Physical address of the venue"
      object :coordinates, of: CoordinatesSchema, description: "Geographic coordinates"
      object :maps, of: MapsSchema, description: "Links to various map services", required: false

      array :locations, of: LocationSchema, description: "Additional event locations, including recommended hotels", required: false

      array :rooms, description: "Rooms within the venue", required: false do
        object do
          string :name, description: "Room name"
          string :floor, description: "Floor location", required: false
          integer :capacity, description: "Room capacity", required: false
          string :instructions, description: "Instructions for finding the room", required: false
        end
      end

      array :spaces, description: "Other spaces within the venue", required: false do
        object do
          string :name, description: "Space name"
          string :floor, description: "Floor location", required: false
          string :instructions, description: "Instructions for finding the space", required: false
        end
      end

      object :accessibility, description: "Accessibility information", required: false do
        boolean :wheelchair, description: "Wheelchair accessible", required: false
        boolean :elevators, description: "Elevators available", required: false
        boolean :accessible_restrooms, description: "Accessible restrooms available", required: false
        string :notes, description: "Additional accessibility notes", required: false
      end

      object :nearby, description: "Nearby amenities and transportation", required: false do
        string :public_transport, description: "Public transportation options", required: false
        string :parking, description: "Parking information", required: false
      end
    end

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
