# frozen_string_literal: true

module Static
  class Speaker < Yerba::Record::Base
    self.path = "data/speakers.yml"

    schema do
      string :name, description: "Full name of the speaker", required: true
      string :slug, description: "URL-friendly slug for the speaker", required: true
      string :github, description: "GitHub username (not a URL)", required: true, pattern: "^([A-Za-z0-9][A-Za-z0-9-]{0,38})?$"

      string :twitter, description: "Twitter/X handle (without @, not a URL)", required: false, pattern: "^([^/:\\s]+)?$"
      string :website, description: "Personal website URL", required: false
      string :mastodon, description: "Full Mastodon profile URL (e.g. https://ruby.social/@username)", required: false, pattern: "^(https?://[^/]+/@[^/\\s]+)?$"
      string :bluesky, description: "Bluesky handle (not a URL)", required: false, pattern: "^([^/:\\s]+)?$"
      string :linkedin, description: "LinkedIn username (the part after /in/, not a URL)", required: false, pattern: "^([^/:\\s]+)?$"
      string :speakerdeck, description: "Speakerdeck username (not a URL)", required: false, pattern: "^([^/:\\s]+)?$"

      array :aliases, description: "Alternative names for the speaker", required: false do
        object do
          string :name, required: true
          string :slug, required: true
        end
      end

      string :canonical_slug, description: "Slug of the canonical speaker profile (for deduplication)", required: false
    end

    identified_by :slug, previously: -> { Array(self["aliases"]).filter_map { |entry| entry["slug"] } }, or_by: %i[github name]

    add_index :name, include: "aliases[].name"
    add_index :slug
    add_index :github

    self.order_by = "name"

    extend Integrity

    validates :aliases, "static/speaker_aliases": true
    validates_with Static::SpeakerSlugValidator
    validates_with Static::SimilarSpeakerNamesValidator, Static::UniqueSpeakersValidator, on: :lint
    validate :website_not_on_twitter

    WEBSITE_DISALLOWED_HOSTS = %w[t.co twitter.com x.com].freeze

    SOCIAL_HANDLE_FIELDS = %w[github twitter mastodon bluesky linkedin speakerdeck].freeze
    IMPORTED_USER_ATTRIBUTES = {
      "github" => :github_handle,
      "twitter" => :twitter,
      "bluesky" => :bsky,
      "mastodon" => :mastodon,
      "linkedin" => :linkedin,
      "speakerdeck" => :speakerdeck,
      "website" => :website
    }.freeze
    SEARCH_INDEX_ON_IMPORT_DEFAULT = ENV.fetch("SEARCH_INDEX_ON_IMPORT", "true") == "true"

    class InvalidSpeakerError < StandardError; end
    class DuplicateSpeakerError < StandardError; end

    def self.find_by(**criteria)
      if criteria.any? && criteria.keys.all? { |key| key.in?(%i[name slug github]) }
        return find_speaker(**criteria)
      end

      super
    end

    def self.find_or_create_by(name:)
      find_by(name: name) || create(name: name)
    end

    def self.find_speaker(name: nil, slug: nil, github: nil)
      name = name&.strip
      slug = slug&.strip
      github = github&.strip

      (slug.present? && all.find_by(slug: slug)) ||
        (github.present? && all.find_by(github: github)) ||
        (name.present? && (all.find_by(name: name) || find_by_github_handle(name))) ||
        nil
    end

    def self.find_by_github_handle(handle)
      return nil if handle.blank?

      all.cached(:speakers_by_github_handle) {
        all.each_with_object({}) { |speaker, index| index[speaker.github.downcase] = speaker if speaker.github.present? }
      }[handle.to_s.strip.downcase]
    end

    def self.add(name:, github: "", slug: nil, **attributes)
      name = name.to_s.strip
      github = github.to_s.strip
      slug = slug&.strip

      raise InvalidSpeakerError, "Speaker name cannot be blank" if name.blank?
      raise DuplicateSpeakerError, "Speaker '#{name}' already exists" if known_reference?(name)
      raise DuplicateSpeakerError, "A speaker with GitHub handle '#{github}' already exists" if github.present? && all.find_by(github: github)

      all.build({"name" => name, "github" => github, "slug" => slug || name.parameterize}.merge(clean_attributes(attributes)))
    end

    def self.upsert(name:, github: "", **attributes)
      raise InvalidSpeakerError, "Speaker name cannot be blank" if name.blank?

      speaker = find_speaker(name: name, github: github)
      return add(name: name, github: github, **attributes) unless speaker

      speaker.assign(github: github, **attributes)
    end

    def self.create(name:, **attributes)
      speakers = all

      add(name: name, **attributes)
      speakers.save!

      find_by(name: name)
    ensure
      unload!
    end

    def self.save!
      all.save!
    end

    def self.changed?
      all.changed?
    end

    def self.clean_attributes(attributes)
      attributes
        .transform_keys(&:to_s)
        .reject { |_, value| value.blank? }
        .transform_values { |value| value.is_a?(String) ? value.strip : value }
    end

    def assign(**attributes)
      self.class.clean_attributes(attributes).each { |key, value| self[key] = value }

      self
    end

    def add_alias(name:, slug: nil)
      self["aliases"] = Array(self["aliases"]) + [{"name" => name, "slug" => (slug || name.parameterize).to_s}]

      self
    end

    def talks
      references = [name, github, *Array(self["aliases"]).pluck("name")].compact_blank.map(&:downcase)

      Static::Talk.all.select { |talk| Array(talk["speakers"]).map(&:downcase).intersect?(references) }
    end

    def social_handle?
      SOCIAL_HANDLE_FIELDS.any? { |field| self[field].to_s.strip.present? }
    end

    def self.import_all!(index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
      imported_users = []
      failed = []
      speakers = all.to_a
      imported_ids = Set.new
      users = ::User.select(:id, :name, :slug, *IMPORTED_USER_ATTRIBUTES.values).to_a
      users_by_github = users.select { |user| user.github_handle.present? }.index_by { |user| user.github_handle.downcase }
      users_by_slug = users.index_by(&:slug)
      user_aliases = ::Alias.where(aliasable_type: "User").pluck(:aliasable_id, :name, :slug).to_set

      puts "Importing the changed ones of #{speakers.count} speakers..."

      ::User.transaction do
        speakers.each do |speaker|
          current = speaker.github.present? ? users_by_github[speaker.github.downcase] : users_by_slug[speaker.slug.presence]
          next if current && imported_ids.exclude?(current.id) && speaker.imported_as?(current, user_aliases)

          user = speaker.import!(index: false)
          next unless user

          imported_users << user
          imported_ids << user.id
        rescue ActiveRecord::RecordInvalid => e
          puts "Couldn't save: #{speaker.name} (#{speaker.github}), error: #{e.message}"
          failed << speaker.name
        end
      end

      imported_users.each { |user| Search::Backend.index(user) } if imported_users.any? && index

      raise ImportError, "Couldn't save #{failed.size} #{"speaker".pluralize(failed.size)}: #{failed.join(", ")}" if failed.any?
    end

    def import!(index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
      user = ::User.find_by_github_handle(github) ||
        ::User.find_by(slug: slug) ||
        ::User.find_by_name_or_alias(name) ||
        ::User.find_by(slug: name.parameterize) ||
        find_user_by_aliases ||
        ::User.new

      if slug.present? && user.slug != slug
        conflicting_user = ::User.find_by(slug: slug)
        if conflicting_user && conflicting_user.id != user.id
          puts "Slug conflict: #{name} (#{github}) wants slug '#{slug}' but it belongs to #{conflicting_user.name} (id:#{conflicting_user.id})"
        end
      end

      user.name = name
      user.slug = slug if slug.present? && !::User.where.not(id: user.id).exists?(slug: slug)
      user.assign_attributes(user_attributes)

      user_changed = user.changed? || user.new_record?
      user.save! if user_changed

      Array(aliases).each do |alias_data|
        next if alias_data.blank?

        alias_name = alias_data["name"]
        alias_slug = alias_data["slug"]

        raise format("No name provided for alias: %s and user: %s", alias_data.inspect, user.inspect) if alias_name.blank?
        raise format("No slug provided for alias: %s and user: %s", alias_data.inspect, user.inspect) if alias_slug.blank?

        conflicting_alias = ::Alias.where(slug: alias_slug).where.not(aliasable_type: "User", aliasable_id: user.id).first
        conflicting_user = ::User.where(slug: alias_slug).where.not(id: user.id).first

        if conflicting_alias
          puts "Alias conflict: #{name} alias '#{alias_name}' (#{alias_slug}) conflicts with alias on #{conflicting_alias.aliasable_type} #{conflicting_alias.aliasable_id}"
          next
        end

        if conflicting_user
          puts "Alias conflict: #{name} alias '#{alias_name}' (#{alias_slug}) conflicts with user #{conflicting_user.name} (id:#{conflicting_user.id})"
          next
        end

        taken_name = ::Alias.find_by(aliasable_type: "User", name: alias_name)

        if taken_name && (taken_name.aliasable_id != user.id || taken_name.slug != alias_slug)
          puts "Alias conflict: #{name} alias '#{alias_name}' (#{alias_slug}) conflicts with the same name on User #{taken_name.aliasable_id} (slug: #{taken_name.slug.inspect})"
          next
        end

        ::Alias.find_or_create_by!(aliasable: user, name: alias_name, slug: alias_slug)
      end

      Search::Backend.index(user) if index && user_changed

      user_changed ? user : nil
    end

    def imported_as?(user, user_aliases)
      user.assign_attributes(name: name, slug: slug, **user_attributes)

      user.changed.empty? && Array(aliases).compact_blank.all? { |entry| user_aliases.include?([user.id, entry["name"], entry["slug"]]) }
    end

    def self.disallowed_website?(url)
      host = URI.parse(url.to_s.strip).host.to_s.downcase
      return false if host.empty?

      WEBSITE_DISALLOWED_HOSTS.any? { |disallowed| host == disallowed || host.end_with?(".#{disallowed}") }
    rescue URI::InvalidURIError
      false
    end

    private

    def website_not_on_twitter
      website = self["website"]
      return unless website.is_a?(String) && self.class.disallowed_website?(website)

      errors.add(:website, %("#{website}" points to t.co, twitter.com or x.com, use the actual website instead (Twitter/X handles belong in the "twitter" field)))
    end

    def user_attributes
      IMPORTED_USER_ATTRIBUTES.filter_map { |field, attribute| [attribute, self[field]] if self[field].present? }.to_h
    end

    def find_user_by_aliases
      Array(aliases).each do |alias_data|
        next unless alias_data.is_a?(Hash)

        user = ::User.find_by(slug: alias_data["slug"]) || ::User.find_by_name_or_alias(alias_data["name"])
        return user if user
      end

      nil
    end
  end
end
