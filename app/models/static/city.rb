# frozen_string_literal: true

module Static
  class City < Yerba::Record::Base
    self.path = "data/featured_cities.yml"

    schema do
      string :name, description: "Full city name"
      string :slug, description: "URL-friendly slug for the city"
      string :state_code, description: "State or province code", required: false
      string :country_code, description: "ISO 3166-1 alpha-2 country code"
      number :latitude, description: "Geographic latitude"
      number :longitude, description: "Geographic longitude"
      array :aliases, of: :string, description: "Alternative names or abbreviations", required: false

      def to_json_schema
        result = super
        result["properties"]["state_code"]["type"] = ["string", "null"]
        result
      end
    end

    identified_by :slug, or_by: :name

    SEARCH_INDEX_ON_IMPORT_DEFAULT = ENV.fetch("SEARCH_INDEX_ON_IMPORT", "true") == "true"

    def self.import_all!(index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
      all.map { |city| city.import!(index: index) }
    end

    def self.alias_lookup
      @alias_lookup ||= all.each_with_object({}) do |city, lookup|
        Array(city.aliases).each do |alias_name|
          lookup[alias_name.downcase] = city
        end
      end
    end

    def self.find_by_name_or_alias(name, country_code: nil)
      candidates = name_lookup.fetch(name.to_s.downcase, [])
      return candidates.first if country_code.blank?

      candidates.find { |city| city.country_code.to_s.casecmp?(country_code.to_s) }
    end

    # Downcased name and alias => featured cities, in file order
    def self.name_lookup
      @name_lookup ||= all.each_with_object({}) do |city, lookup|
        [city.name, *Array(city.aliases)].compact.map(&:downcase).uniq.each do |key|
          (lookup[key] ||= []) << city
        end
      end
    end

    def self.unload!
      super

      @alias_lookup = nil
      @name_lookup = nil
    end

    def import!(index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
      city_record = ::City.find_by(slug: slug)
      city_record ||= ::City.find_by(name: name, state_code: state_code, country_code: country_code)
      city_record ||= find_by_yaml_aliases
      city_record ||= ::City.new

      city_record.assign_attributes(
        name: name,
        state_code: state_code,
        country_code: country_code,
        latitude: latitude,
        longitude: longitude,
        featured: true,
        slug: slug
      )

      begin
        city_record.save!
      rescue ActiveRecord::RecordInvalid => e
        Rails.logger.error("Failed to import city #{name} (#{slug}): #{e.message}")
        raise e
      end

      city_record.sync_aliases_from_list(aliases) if aliases.present?

      Search::Backend.index(city_record) if index

      city_record
    end

    private

    def find_by_yaml_aliases
      return nil if aliases.blank?

      aliases.each do |alias_name|
        city = ::City.where(country_code: country_code).where("LOWER(name) = ?", alias_name.downcase).first

        return city if city

        city = ::City.find_by_alias(alias_name, country_code: country_code)

        return city if city
      end

      nil
    end
  end
end
