# frozen_string_literal: true

class SubVideoSchema < ApplicationSchema
  string :id, required: true
  string :old_id, description: "Previous id, kept so production records can be migrated to the new id on the next seed", required: false
  string :title, required: false
  string :raw_title, required: false
  string :original_title, description: "Original title in native language", required: false
  string :description, required: false
  string :kind, description: "Type of video (e.g., 'keynote', 'lightning')", required: false, enum: Talk.kinds.keys
  array :speakers, of: :string, required: false
  string :date, required: false, pattern: "^\\d{4}-\\d{2}-\\d{2}$"
  string :published_at, required: false, min_length: 1
  string :announced_at, required: false, min_length: 1
  string :video_provider, description: "Use 'parent' if there is one video", required: true, enum: (Talk.video_providers.keys - ["children"])
  string :video_id, required: true
  string :language, enum: Language.english_names, required: false
  array :languages, description: "Languages of a talk given in more than one language, the main one first (instead of language)", required: false, min_items: 2, unique: true do
    string enum: Language.english_names
  end
  string :track, required: false
  string :location, description: "Location within the venue", required: false
  string :start_cue, description: "Start time cue in video (MM:SS, HH:MM:SS, or 'TODO')", required: false, pattern: "^(TODO|\\d{1,2}:\\d{2}(:\\d{2})?)$"
  string :end_cue, description: "End time cue in video (MM:SS, HH:MM:SS, or 'TODO')", required: false, pattern: "^(TODO|\\d{1,2}:\\d{2}(:\\d{2})?)$"
  string :thumbnail_cue, description: "Thumbnail time cue (MM:SS, HH:MM:SS, or 'TODO')", required: false, pattern: "^(TODO|\\d{1,2}:\\d{2}(:\\d{2})?)$"
  string :slides_url, required: false
  array :additional_resources, of: AdditionalResourceSchema, required: false
  string :thumbnail_xs, required: false
  string :thumbnail_sm, required: false
  string :thumbnail_md, required: false
  string :thumbnail_lg, required: false
  string :thumbnail_xl, required: false
  string :thumbnail_classes, required: false
  array :alternative_recordings, of: AlternativeRecordingSchema, required: false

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
