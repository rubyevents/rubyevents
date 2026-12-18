# frozen_string_literal: true

class VideoSchema < ApplicationSchema
  data_file "**/videos.yml", selector: "[]"

  string :id, description: "Unique identifier for the video", required: true
  string :old_id, description: "Previous id, kept so production records can be migrated to the new id on the next seed", required: false
  string :title, description: "Title of the talk"
  string :raw_title, description: "Original/raw title from the video source", required: false
  string :original_title, description: "Original title in native language", required: false
  string :description, description: "Description of the talk"
  string :slug, description: "URL-friendly slug", required: false
  string :kind, description: "Type of video (e.g., 'keynote', 'lightning_talk')", required: false, enum: Talk::KIND_LABELS.keys
  string :status, description: "Status of the video", required: false

  array :speakers, of: :string, description: "List of speaker names", required: false
  array :talks, of: SubVideoSchema, description: "Sub-talks for panel discussions", required: false

  string :date, description: "Date of the talk (YYYY-MM-DD format)", required: true, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
  string :start_time, description: "Scheduled start time of the talk", required: false, pattern: "^\\d{2}:\\d{2}$"
  string :end_time, description: "Scheduled end time of the talk", required: false, pattern: "^\\d{2}:\\d{2}$"
  string :published_at, description: "When the video was published (YYYY-MM-DD, or YYYY-MM-DDTHH:MM:SSZ in UTC)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}(T\\d{2}:\\d{2}:\\d{2}Z)?$"
  string :announced_at, description: "When the talk was announced (YYYY-MM-DD, or YYYY-MM-DDTHH:MM:SSZ in UTC)", required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}(T\\d{2}:\\d{2}:\\d{2}Z)?$"
  string :location, description: "Location within the venue", required: false

  string :video_provider, description: "Video hosting provider", enum: (Talk.video_providers.keys - ["parent"])
  string :video_id, description: "Video ID on the provider platform"
  string :start_cue, description: "Where this talk starts in a video it shares with other talks, like a meetup's full recording (MM:SS, HH:MM:SS, or 'TODO')", required: false, pattern: "^(TODO|\\d{1,2}:\\d{2}(:\\d{2})?)$"
  string :end_cue, description: "Where this talk ends in a shared video (MM:SS, HH:MM:SS, or 'TODO')", required: false, pattern: "^(TODO|\\d{1,2}:\\d{2}(:\\d{2})?)$"
  string :thumbnail_cue, description: "Thumbnail time cue in a shared video (MM:SS, HH:MM:SS, or 'TODO')", required: false, pattern: "^(TODO|\\d{1,2}:\\d{2}(:\\d{2})?)$"

  boolean :external_player, description: "Whether to use external player", required: false
  string :external_player_url, description: "URL for external player", required: false
  string :track, description: "Conference track (e.g., 'Main Stage', 'Workshop')", required: false
  string :language, description: "Language of the talk", enum: Language.english_names, required: false
  array :languages, description: "Languages of a talk given in more than one language, the main one first (instead of language)", required: false, min_items: 2, unique: true do
    string enum: Language.english_names
  end
  string :slides_url, description: "URL to the slides", required: false

  array :alternative_recordings, of: AlternativeRecordingSchema, description: "Alternative video recordings", required: false
  array :additional_resources, of: AdditionalResourceSchema, description: "Additional resources related to the talk", required: false

  string :thumbnail_xs, description: "Extra small thumbnail URL", required: false
  string :thumbnail_sm, description: "Small thumbnail URL", required: false
  string :thumbnail_md, description: "Medium thumbnail URL", required: false
  string :thumbnail_lg, description: "Large thumbnail URL", required: false
  string :thumbnail_xl, description: "Extra large thumbnail URL", required: false
  string :thumbnail_classes, description: "CSS classes for thumbnail", required: false

  given video_provider: "youtube" do
    requires :published_at
    validates :published_at, type: :string, not_value: "TODO", min_length: 1, pattern: "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}Z$"
    validates :video_id, type: :string, pattern: "^[A-Za-z0-9_-]{11}$"
  end

  given video_provider: "vimeo" do
    validates :video_id, type: :string, pattern: "^\\d+$"
  end

  given video_provider: "mp4" do
    validates :video_id, type: :string, pattern: "^https?://"
  end

  dependent :published_at do
    validates :video_provider, enum: Talk::WATCHABLE_PROVIDERS
  end
end
