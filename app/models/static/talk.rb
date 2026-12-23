# frozen_string_literal: true

module Static
  class Talk < Yerba::Record::Base
    SEARCH_INDEX_ON_IMPORT_DEFAULT = ENV.fetch("SEARCH_INDEX_ON_IMPORT", "true") == "true"

    self.path = "data/*parent_path/:series_id/:event_id/videos.yml"
    self.skipped_beside = "series.yml"
    self.flatten = true

    schema VideoSchema

    identified_by :id, previously: :old_id, or_by: %i[video_id title], owner: :event_id

    belongs_to :event
    has_one :series, through: :event
    has_many :talks, nested: true
    has_many :alternative_recordings, nested: true, class_name: "Static::Talk::AlternativeRecording"

    has_file :thumbnail, "app/assets/images/thumbnails/:event_id/**/:video_id.webp"
    has_files :child_thumbnails, "app/assets/images/thumbnails/:event_id/:id"

    scope :top_level, -> { where.missing(:parent) }
    scope :youtube, -> { where(video_provider: "youtube") }
    scope :youtube_missing_published_at, -> { youtube.where(published_at: [nil, "", "TODO"]) }

    references :speakers

    add_index :id
    add_index :video_id

    def self.find_by_static_id(id)
      find_by(id: id)
    end

    def self.find_by_video_id(video_id)
      find_by(video_id: video_id)
    end

    def self.import_all!(index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
      import!(index: index)
    end

    def self.import!(event: nil, index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
      imported = {}
      failed = []

      all.each do |talk|
        parent_talk = talk.parent && imported[talk.parent]
        next if talk.parent && parent_talk.nil?

        imported[talk] = talk.import!(event: event, parent_talk: parent_talk, index: index)
      rescue ActiveRecord::RecordInvalid => e
        puts "Couldn't save: #{talk.title} (#{talk.id}), error: #{e.message}"
        failed << talk.id
      end

      raise ImportError, "Couldn't save #{failed.size} #{"talk".pluralize(failed.size)}: #{failed.join(", ")}" if failed.any?

      imported.values.compact
    end

    # Returns an array of top-level talks and their child talks.
    def self.pairs
      top_level.map { |talk| [talk, talk.talks.to_a] }
    end

    def self.ids
      all.filter_map(&:id)
    end

    def self.old_ids
      all.filter_map(&:old_id)
    end

    def self.removed_ids
      all.documents.flat_map do |document|
        next [] if document.path.blank?

        params = path_params_for(document.path) || {}
        event = Static::Event.find_by_file_path(Static::Event.path_for({parent_path: params[:parent_path], series_id: params[:series_id], id: params[:event_id]}))

        Array(event&.[]("removed_talk_ids"))
      end
    end

    def self.talks_by_id
      all.index_by(&:id).except(nil)
    end

    def old_id
      self["old_id"]
    end

    def raw_title
      self["raw_title"] || title
    end

    def description
      self["description"] || ""
    end

    # A talk sets either `language` or, when it was given in more than one, `languages` with the main one first
    def language
      self["language"].presence || languages.first
    end

    def languages
      Array(self["languages"]).compact_blank.presence || Array(self["language"].presence)
    end

    def language_set?
      self["language"].present? || self["languages"].present?
    end

    def start_cue
      self["start_cue"]
    end

    def end_cue
      self["end_cue"]
    end

    def kind
      self["kind"].presence || ::Talk::Kind.from_title(title).to_s
    end

    def thumbnail_cue
      duration_to_formatted_cue(ActiveSupport::Duration.build(thumbnail_cue_in_seconds))
    end

    def duration_fs
      duration_to_formatted_cue(duration)
    end

    def duration_to_formatted_cue(duration)
      Duration.seconds_to_formatted_duration(duration)
    end

    def duration
      ActiveSupport::Duration.build(duration_in_seconds)
    end

    def duration_in_seconds
      end_cue_in_seconds - start_cue_in_seconds
    end

    def start_cue_in_seconds
      convert_cue_to_seconds(start_cue)
    end

    def end_cue_in_seconds
      convert_cue_to_seconds(end_cue)
    end

    def thumbnail_cue_in_seconds
      (self["thumbnail_cue"] && self["thumbnail_cue"] != "TODO") ? convert_cue_to_seconds(self["thumbnail_cue"]) : (start_cue_in_seconds + 5)
    end

    def convert_cue_to_seconds(cue)
      Static::Validators::CueDuration.cue_to_seconds(cue)
    end

    def meta_talk?
      attributes.key?("talks")
    end

    def import!(event: nil, parent_talk: nil, index: SEARCH_INDEX_ON_IMPORT_DEFAULT)
      if title.blank?
        puts "Ignored video: #{raw_title}"
        return nil
      end

      event ||= self.event&.event_record

      raise "Event not found for video #{id}" unless event

      talk = find_or_initialize_talk
      talk.parent_talk = parent_talk
      talk.update_from_yml_metadata!(event: event)
      merge_old_talk!(talk) if talk.persisted?

      Search::Backend.index(talk) if index

      talk
    end

    def find_or_initialize_talk
      talk = ::Talk.find_by(static_id: id)
      talk ||= ::Talk.find_by(static_id: old_id) if old_id.present?
      talk ||= ::Talk.new
      talk.static_id = id
      talk
    end

    # When both the old and the new id already have a talk, `find_or_initialize_talk` can't rename the old one, so its
    # history moves to the new talk before it's removed.
    def merge_old_talk!(talk)
      return if old_id.blank? || old_id == id
      return if Static::Talk.find_by_static_id(old_id)

      old_talk = ::Talk.where.not(id: talk.id).find_by(static_id: old_id)
      return unless old_talk

      ::Talk.transaction do
        old_talk.watched_talks.find_each do |watched_talk|
          existing = talk.watched_talks.find_by(user_id: watched_talk.user_id)
          next if existing && (existing.watched? || !watched_talk.watched?)

          existing&.destroy!
          watched_talk.update!(talk: talk)
        end

        old_talk.watch_list_talks.find_each do |entry|
          entry.update!(talk: talk) unless talk.watch_list_talks.exists?(watch_list_id: entry.watch_list_id)
        end

        old_talk.talk_transcripts.update_all(talk_id: talk.id) if talk.talk_transcripts.none?
        old_talk.child_talks.where.not(id: talk.id).update_all(parent_talk_id: talk.id)
        old_talk.aliases.update_all(aliasable_id: talk.id)
        old_talk.reload.destroy!

        if old_talk.slug.present? && old_talk.slug != talk.slug && !::Alias.exists?(slug: old_talk.slug) && !::Alias.exists?(aliasable_type: "Talk", name: old_talk.slug)
          talk.aliases.create!(name: old_talk.slug, slug: old_talk.slug)
        end
      end
    end
  end
end
