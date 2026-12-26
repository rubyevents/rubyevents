# frozen_string_literal: true

module Static
  class Event < Yerba::Record::Base
    include ActionView::Helpers::DateHelper
    include OwnedImports
    include LocationParsing

    self.path = "data/*parent_path/:series_id/:id/event.yml"

    schema do
      string :id, description: "Unique identifier for the event, matches the event folder name"
      array :old_ids, of: :string, description: "Previous ids, kept so the production event is moved to the new id on the next seed and its old URLs keep working", required: false
      array :old_talk_ids, of: :string, description: "Ids of talks this event replaces, like a meetup that was a talk with nested talks in its group's videos.yml. The next seed turns their URLs into redirects to this event", required: false

      string :title, description: "Full name of the event (e.g., 'RailsConf 2024')"
      string :subtitle, description: "The event's own name or theme next to its title, like a meetup's 'Pubnite' or 'Ruby Tuesday #12'", required: false
      string :description, description: "Description of the event", required: false
      array :aliases, of: :string, description: "Alternative names for the event", required: false

      string :kind, description: "Type of event", enum: ::Event.kinds.keys, required: true
      boolean :hybrid, description: "Whether the event has both in-person and online attendance", required: false
      string :status,
        description: "Event status",
        enum: ["cancelled", "postponed", "scheduled"],
        required: false
      boolean :last_edition, description: "Whether this is the last edition of the event", required: false
      boolean :ruby_focused,
        description: "Whether the event is about Ruby (default true). Set to false for an event like a general programming conference that only had a Ruby talk, so it stays out of the event listings",
        required: false

      string :pre_date, description: "Date of pre-conference activities (workshops, pre-party, pre-registration) held before start_date (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
      string :start_date, description: "Start date of the event (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
      string :end_date, description: "End date of the event (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
      string :post_date, description: "Date of post-conference activities (community day, city tours) held after end_date (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
      string :start_time, description: "Start time of a one-day event, like a meetup (HH:MM, in the event's timezone)", required: false, pattern: "^\\d{2}:\\d{2}$"
      string :end_time, description: "End time of a one-day event, like a meetup (HH:MM, in the event's timezone)", required: false, pattern: "^\\d{2}:\\d{2}$"
      string :recordings_published_date, description: "Date when the event's recordings were published (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
      string :announced_on, description: "Date when the event was announced (YYYY-MM-DD format)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
      string :date_precision,
        description: "Precision of the date (when exact dates are unknown)",
        enum: ["year", "month", "day"],
        required: false

      string :location, description: "Location in 'City, Country' format with the country written out (e.g., 'Detroit, MI, United States' or 'Tokyo, Japan'), or 'online'"
      string :timezone, description: "IANA time zone identifier, e.g. America/New_York", enum: TZInfo::Timezone.all_identifiers

      array :youtube_channels, of: YouTubeChannelSchema, description: "YouTube channels associated with this event", required: false
      array :feeds, of: FeedSourceSchema, description: "External feeds (iCal, RSS, social) for this event", required: false
      array :additional_resources, of: AdditionalResourceSchema, description: "Resources about the event as a whole, like the slides or write-up of a meetup", required: false
      array :removed_talk_ids, of: :string, description: "Ids of talks that were intentionally removed from videos.yml, so the removal is not mistaken for an unrecorded rename", required: false
      string :playlist, description: "YouTube playlist/Vimeo showcase link", required: false

      string :website, description: "Official event website URL", required: false
      string :original_website, description: "Original/archived website URL", required: false
      string :twitter, description: "Twitter/X handle (without @)", required: false
      string :facebook, description: "Facebook event or page URL", required: false
      string :linkedin, description: "LinkedIn event or page URL", required: false
      string :instagram, description: "Instagram handle (without @)", required: false
      string :mastodon, description: "Full Mastodon profile URL", required: false
      string :github, description: "GitHub organization or repository URL", required: false
      string :meetup, description: "Meetup.com event URL (e.g., 'https://www.meetup.com/lrug/events/123456789/')", required: false
      string :luma, description: "Luma event URL", required: false
      string :kommunity, description: "Kommunity event URL", required: false
      string :tickets_url, description: "URL to purchase tickets (e.g., Tito, Eventbrite, Luma)", required: false

      string :banner_background, description: "CSS background value for the banner (color or gradient)", required: false
      string :featured_background, description: "CSS background color for featured cards", required: false
      string :featured_color, description: "CSS text color for featured cards", required: false

      any_of :coordinates, description: "Geographic coordinates (use 'coordinates: false' for online events)", required: false do
        object do
          number :latitude, description: "Latitude coordinate"
          number :longitude, description: "Longitude coordinate"
        end

        boolean
      end
    end

    identified_by :id, previously: :old_ids, or_by: :title, owner: :series_id

    belongs_to :series, class_name: "Static::EventSeries"

    has_many :talks, class_name: "Static::Talk"
    has_many :cfps
    has_many :sponsors
    has_many :involvements
    has_many :stickers, class_name: "Static::Sticker"
    has_many :stamps, class_name: "Static::EventStamp"

    has_one :venue
    has_one :schedule

    has_files :images, "app/assets/images/events/:series_id/:id"
    has_files :thumbnails, "app/assets/images/thumbnails/:id", recursive: true

    has_file :avatar, "app/assets/images/events/:series_id/:id/avatar.webp"
    has_file :banner, "app/assets/images/events/:series_id/:id/banner.webp"
    has_file :card, "app/assets/images/events/:series_id/:id/card.webp"
    has_file :featured, "app/assets/images/events/:series_id/:id/featured.webp"
    has_file :poster, "app/assets/images/events/:series_id/:id/poster.webp"

    validates :start_date, :end_date, presence: {message: "is required"}
    validate :iso8601_dates
    validates :start_time, :end_time, absence: {message: ->(event, _data) { "is only for one-day events, this one runs from #{event["start_date"]} to #{event["end_date"]}. Put the hours of each day in its schedule.yml instead" }}, if: :multi_day?
    validates :start_date, comparison: {less_than_or_equal_to: :end_date, message: ->(event, _data) { "(#{event["start_date"]}) must be on or before end_date (#{event["end_date"]})" }}, if: :dated?
    validates :pre_date, comparison: {less_than: ->(event) { event["start_date"] }, message: ->(event, data) { "(#{data[:value]}) must be before start_date (#{event["start_date"]})" }}, allow_blank: true, if: :dated?
    validates :post_date, comparison: {greater_than: ->(event) { event["end_date"] }, message: ->(event, data) { "(#{data[:value]}) must be after end_date (#{event["end_date"]})" }}, allow_blank: true, if: :dated?
    validates :start_date, :end_date, "static/date_precision": true
    validate :description_length, unless: :meetup?

    validates :id, matches_path: true, on: :lint
    validates :location, "static/city_name": true, on: :lint
    validates :youtube_channels, "static/duplicate_youtube_channels": true, on: :lint
    validates :removed_talk_ids, "static/removed_talk_ids": true, on: :lint
    validates :recordings_published_date, absence: {message: ->(_event, data) { "(#{data[:value]}) must not be set for meetups" }}, if: :meetup?, on: :lint
    validates :recordings_published_date, absence: {message: ->(event, data) { "(#{data[:value]}) must not be set for an event that has not started yet (start_date #{event["start_date"]} is in the future)" }}, if: :upcoming?, unless: :meetup?, on: :lint

    validates_with Static::CityStateConsistencyValidator, on: :lint
    validates_with Static::RecordingsPublishedDateValidator, on: :lint, unless: -> { meetup? || upcoming? }
    validates_with Static::BrandColorsValidator, on: :lint
    validates_with Static::SeriesSocialsValidator, on: :lint, duplicated: %w[facebook github instagram luma mastodon meetup twitter], missing: %w[facebook instagram mastodon twitter]
    validates :location, "static/location_country": true, on: :lint
    validate :meetup_id_matches_series_and_date, if: :meetup?, on: :lint
    validates_with Static::MeetupTitleValidator, if: :meetup?, on: :lint
    validates_with Static::EventRenamesValidator, on: :lint

    DESCRIPTION_MAXIMUM = 350
    SEARCH_INDEX_ON_IMPORT_DEFAULT = ENV.fetch("SEARCH_INDEX_ON_IMPORT", "true") == "true"

    class << self
      def find_by_slug(slug)
        slug_index[slug]
      end

      def import_all!(index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
        all.each { |event| event.import!(index: index) }
      end

      def import_meetups!(index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
        all.select { |event| event.meetup? }.each { |event| event.import!(index: index) }
      end

      def import_recent!(index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
        import_cutoff = 6.months.ago

        all.select { |event| event.end_date.is_a?(Date) && event.end_date >= import_cutoff }.each { |event| event.import!(index: index) }
      end

      def build(series_slug:)
        document = Yerba::Document.from({})
        record = new(document: document)

        record.series_id = series_slug
        record.parent_path = Static::EventSeries.find_by_slug(series_slug)&.parent_path

        record
      end

      def create(series_slug:, title:, id: nil, slug: nil, videos_file: true, **attributes)
        series = Static::EventSeries.find_by_slug(series_slug)
        raise ArgumentError, "Event series '#{series_slug}' not found" unless series

        slug ||= title.parameterize

        if id.present? && id != slug
          raise ArgumentError, "id must match the event folder name ('#{slug}'), got '#{id}'"
        end

        record = new(id: slug, title: title, **attributes.reject { |_, value| value.nil? || value == "" || value == [] })
        record.series_id = series_slug
        record.parent_path = series.parent_path
        record.save!(videos_file: videos_file)

        unload!

        record
      end

      def find_or_create_by(series_slug:, title:, **attributes)
        slug = attributes[:slug] || title.parameterize

        find_by_slug(slug) || create(series_slug: series_slug, title: title, **attributes)
      end

      def unload!
        super
        @slug_index = nil
      end

      private

      def slug_index
        @slug_index ||= all.index_by(&:slug)
      end
    end

    def featured?
      within_next_days? || today? || past?
    end

    def banner_background
      self["banner_background"].presence || series&.banner_background
    end

    def featured_background
      self["featured_background"].presence || series&.featured_background
    end

    def featured_color
      self["featured_color"].presence || series&.featured_color
    end

    def ruby_focused?
      self["ruby_focused"] != false
    end

    def today?
      if start_date.present?
        return start_date.today?
      end

      if end_date.present?
        return end_date.today?
      end

      if event_record.present? && event_record.start_date
        return event_record.start_date.today?
      end

      if event_record.present? && event_record.end_date
        return event_record.end_date.today?
      end

      false
    end

    def within_next_days?
      period = 4.days

      if end_date.present?
        return ((end_date - period)..end_date).cover?(Date.today)
      end

      if start_date.present?
        return ((start_date - period)..start_date).cover?(Date.today)
      end

      if event_record.present? && event_record.start_date
        return ((event_record.start_date - period)..event_record.start_date).cover?(Date.today)
      end

      if event_record.present? && event_record.end_date
        return ((event_record.end_date - period)..event_record.end_date).cover?(Date.today)
      end

      false
    end

    def past?
      if end_date.present?
        end_date.past?
      elsif event_record.present? && event_record.end_date.present?
        event_record.end_date.past?
      else
        false
      end
    end

    def conference?
      kind == "conference"
    end

    def meetup?
      kind == "meetup"
    end

    def multi_day?
      dated? && self["start_date"].to_s.strip != self["end_date"].to_s.strip
    end

    def upcoming?
      start_date.is_a?(Date) && start_date.future?
    end

    def dated?
      iso8601_date?(self["start_date"]) && iso8601_date?(self["end_date"])
    end

    def retreat?
      kind == "retreat"
    end

    def hackathon?
      kind == "hackathon"
    end

    def slug
      self["id"]
    end

    def old_ids
      Array(self["old_ids"]).compact_blank
    end

    def old_talk_ids
      Array(self["old_talk_ids"]).compact_blank
    end

    def imported?
      ::Event.exists?(slug: slug)
    end

    def event_record
      @event_record ||= ::Event.find_by(slug: slug) || import!
    end

    def start_date
      Date.parse(self["start_date"])
    rescue TypeError, Date::Error
      self["start_date"]
    end

    def end_date
      Date.parse(self["end_date"])
    rescue TypeError, Date::Error
      self["end_date"]
    end

    def published_date
      Date.parse(recordings_published_date)
    rescue TypeError, Date::Error
      nil
    end

    def time_zone
      return nil if attributes["timezone"].blank?

      ActiveSupport::TimeZone[attributes["timezone"]]
    end

    def home_sort_date(event_record: nil)
      event_record ||= self.event_record

      if published_date
        return published_date
      end

      if end_date.present?
        return end_date
      end

      if start_date.present?
        return start_date
      end

      if event_record.present?
        return event_record.start_date
      end

      Time.at(0)
    end

    def import!(index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
      return if Rails.env.test? && !ENV["SEED_SMOKE_TEST"]

      event = import_event!

      import_cfps!(event)
      import_videos!(event, index: index)
      migrate_old_talks!(event)
      import_sponsors!(event)
      import_involvements!(event)

      Search::Backend.index(event) if index

      event
    end

    def import_event!
      event = ::Event.find_by(slug: slug) || renamed_event_record || ::Event.new(slug: slug)

      event.assign_attributes(
        slug: slug,
        name: title,
        subtitle: self["subtitle"].to_s,
        date: attributes["date"],
        date_precision: attributes["date_precision"] || "day",
        series: series.event_series_record,
        website: website,
        country_code: country&.alpha2,
        city: resolved_city,
        state_code: state_code,
        location: location,
        start_date: start_date,
        end_date: end_date,
        kind: kind,
        ruby_focused: ruby_focused?,
        featured_background: featured_background,
        featured_color: featured_color,
        banner_background: banner_background,
        recordings_published_date: published_date,
        home_sort_date: home_sort_date(event_record: event)
      )

      if (venue_record = venue)
        venue_coordinates = venue_record["coordinates"] || {}

        event.assign_attributes(
          latitude: venue_coordinates["latitude"],
          longitude: venue_coordinates["longitude"]
        )
      else
        event.assign_attributes(
          latitude: coordinates.is_a?(Hash) ? coordinates.dig("latitude") : nil,
          longitude: coordinates.is_a?(Hash) ? coordinates.dig("longitude") : nil
        )
      end

      event.save! if event.changed? || event.new_record?

      event.sync_aliases_from_list(aliases) if aliases.present?
      sync_old_slugs!(event)

      puts event.slug unless Rails.env.test?

      event
    rescue ActiveRecord::RecordInvalid => e
      error_location = ActiveSupport::BacktraceCleaner.new.clean_locations(e.backtrace_locations).first
      puts "::error file=#{error_location&.path},line=#{error_location&.lineno}::#{e.record.class} (#{e.record&.to_param}) - #{e.detailed_message}"
      raise e
    end

    def migrate_old_talks!(event)
      return if old_talk_ids.empty?

      old_talks = ::Talk.where(static_id: old_talk_ids)

      old_talks.where(meta_talk: true).or(old_talks.where(video_provider: "children")).find_each do |talk|
        if talk.child_talks.exists?
          puts "::warning::Talk #{talk.static_id} still has nested talks, so it doesn't redirect to #{event.slug} yet"
          next
        end

        ::Alias.where(aliasable: talk).find_each do |talk_alias|
          if ::Alias.where(slug: talk_alias.slug).where.not(id: talk_alias.id).exists? || ::Alias.exists?(aliasable_type: "Event", name: talk_alias.name)
            talk_alias.destroy!
          else
            talk_alias.update!(aliasable: event)
          end
        end

        if talk.slug.present? && talk.slug != event.slug && !::Alias.exists?(slug: talk.slug) && !::Alias.exists?(aliasable_type: "Event", name: talk.slug)
          event.slug_aliases.create!(name: talk.slug, slug: talk.slug)
        end

        if talk.video_provider.in?(::Talk::WATCHABLE_PROVIDERS)
          replacements = event.talks.where(video_provider: talk.video_provider, video_id: talk.video_id).where.not(id: talk.id).to_a

          talk.watched_talks.watched.find_each do |watched_talk|
            replacements.each do |cut_talk|
              cut_talk.watched_talks.find_or_create_by!(user_id: watched_talk.user_id) do |copy|
                copy.watched = true
                copy.watched_on = watched_talk.watched_on
                copy.watched_at = watched_talk.watched_at
                copy.feedback = watched_talk.read_attribute(:feedback)
                copy.feedback_shared_at = watched_talk.feedback_shared_at
              end
            end
          end
        else
          replacements = event.talks.watchable.where.not(id: talk.id).to_a

          talk.watched_talks.watched.includes(:user).find_each do |watched_talk|
            ::EventParticipation.record(user: watched_talk.user, event: event, role: "attendee")
          end
        end

        talk.watch_list_talks.includes(:watch_list).find_each do |entry|
          replacements.each { |replacement| entry.watch_list.watch_list_talks.find_or_create_by!(talk: replacement) }
        end

        talk.reload.destroy!
      end
    end

    def renamed_event_record
      old_ids.each do |old_id|
        event = ::Event.find_by(slug: old_id)
        return event if event
      end

      nil
    end

    def sync_old_slugs!(event)
      ::Event.where(slug: old_ids).where.not(id: event.id).find_each do |merged|
        next if merged.talks.exists?

        merged.event_participations.includes(:user).find_each do |participation|
          ::EventParticipation.record(user: participation.user, event: event, role: participation.role)
        end

        ::EventCheckIn.where(event: merged).find_each do |check_in|
          check_in.update!(event: event) unless ::EventCheckIn.exists?(connect_id: check_in.connect_id, event: event)
        end
        ::EventCheckIn.where(event: merged).delete_all

        ::Event.where(canonical_id: merged.id).where.not(id: event.id).update_all(canonical_id: event.id)
        event.update_columns(canonical_id: nil) if event.canonical_id == merged.id
        merged.slug_aliases.update_all(aliasable_id: event.id)
        merged.slug_aliases.reset

        merged.destroy!
      end

      old_ids.each do |old_id|
        next if ::Alias.exists?(slug: old_id)

        event.slug_aliases.create!(name: old_id, slug: old_id)
      end
    end

    def import_cfps!(event)
      return unless cfps.exist?

      import_cfps_into!(event, cfps)
    end

    def import_videos!(event, index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
      return unless imported?
      return unless talks.exist?

      talks.import!(event: event, index: index)

      destroy_removed_talks!(event)
    rescue ActiveRecord::RecordInvalid => e
      error_location = ActiveSupport::BacktraceCleaner.new.clean_locations(e.backtrace_locations).first
      puts "::error file=#{error_location&.path},line=#{error_location&.lineno}::#{e.record.class} (#{e.record&.to_param}) - #{e.detailed_message}"
      raise e
    end

    def destroy_removed_talks!(event)
      ids = Array(attributes["removed_talk_ids"])
      return if ids.empty?

      event.talks.where(static_id: ids).find_each do |talk|
        puts "Removing talk #{talk.static_id}" unless Rails.env.test?

        talk.destroy!
      end
    end

    def import_sponsors!(event)
      return unless imported?
      return unless sponsors.exist?

      import_sponsors_into!(event, sponsors)
    end

    def import_involvements!(event)
      return unless imported?
      return unless involvements.exist?

      import_involvements_into!(event, involvements)
    end

    def series_slug
      series_id
    end

    def event_dir
      File.dirname(file_path)
    end

    def persist_path
      return nil if series_slug.blank? || self["id"].blank?

      self.class.path_for({parent_path: parent_path, series_id: series_slug, id: self["id"]})
    end

    private def missing_parent_message(directory, to)
      relative_directory = Pathname.new(directory).relative_path_from(Pathname.new(path_root.to_s))

      %(The series "#{to[:series_id]}" doesn't exist yet (no #{relative_directory}/series.yml). ) +
        %(Create it first, for example in `bin/rails console` with `Static::EventSeries.create(name: "#{to[:series_id].titleize}", slug: "#{to[:series_id]}", kind: "#{kind}")`, ) +
        %(then move the event again.)
    end

    def save!(videos_file: true, **options)
      self["id"] = self["title"]&.parameterize if new_record? && self["id"].blank?

      super(**options)

      talks.ensure_file! if @was_new_record && videos_file
    end

    private

    def description_length
      length = self["description"].to_s.strip.length
      return if length <= DESCRIPTION_MAXIMUM

      errors.add(:description, "is #{length} characters long, but it's shown in the event page header and on event cards, so please keep it to #{DESCRIPTION_MAXIMUM} characters or fewer.")
    end

    def iso8601_dates
      %w[start_date end_date].each do |field|
        value = self[field].to_s.strip
        next if value.empty? || iso8601_date?(value)

        errors.add(field, %("#{value}" is not a date, use YYYY-MM-DD and set `date_precision` to "month" or "year" when the exact date is unknown))
      end
    end

    # A meetup's folder, and so its id, is its series and date: "data/lrug/lrug-2026-01-12/event.yml",
    # with a counter for another meetup of the series on the same day: "lrug-2026-01-12-2".
    def meetup_id_matches_series_and_date
      series_folder = File.basename(File.dirname(file_path.to_s, 2))
      date = self["start_date"].to_s
      base = "#{series_folder}-#{date}"
      expected_ids = date.match?(/\A\d{4}-\d{2}-\d{2}\z/) ? [base, *(2..9).map { |counter| "#{base}-#{counter}" }] : []
      return if expected_ids.include?(self["id"].to_s)

      errors.add(:base, %(meetup id "#{self["id"]}" should be "#{expected_ids.first || "#{series_folder}-YYYY-MM-DD"}", its series and date, with "-2", "-3", ... for another meetup on the same day. The folder is named after the id.), at: "id")
    end

    def iso8601_date?(value)
      value.to_s.strip.match?(/\A\d{4}-\d{2}-\d{2}\z/) && Date.iso8601(value.to_s.strip)
    rescue Date::Error
      false
    end
  end
end
