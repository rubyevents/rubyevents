module TalksHelper
  def seconds_to_formatted_duration(seconds)
    Duration.seconds_to_formatted_duration(seconds, raise: false)
  end

  TALK_KIND_ICONS = {
    "keynote" => "bullseye",
    "talk" => "microphone",
    "lightning_talk" => "bolt",
    "open_mic" => "microphone",
    "announcement" => "bell",
    "city_pitch" => "city",
    "panel" => "user-group",
    "workshop" => "laptop-code",
    "gameshow" => "party-horn",
    "podcast" => "podcast",
    "q_and_a" => "circle-question",
    "discussion" => "comments",
    "fireside_chat" => "fire",
    "interview" => "comment-dots",
    "award" => "star",
    "demo" => "display",
    "trailer" => "video",
    "recap" => "clock-rotate-left",
    "aftermovie" => "video",
    "intro" => "play",
    "outro" => "rotate-left"
  }.freeze

  def talk_kind_icon(kind)
    TALK_KIND_ICONS.fetch(kind.to_s, "microphone")
  end

  def talk_watch_status(talk)
    if talk.scheduled? || talk.parent_talk&.scheduled?
      {label: "Scheduled", icon: "clock"}
    elsif talk.not_recorded? || talk.parent_talk&.not_recorded?
      {label: "Not Recorded", icon: "video-slash"}
    elsif talk.not_published? || talk.parent_talk&.not_published?
      {label: "Not Published", icon: "upload"}
    elsif talk.video_unavailable?
      {label: "Unavailable", icon: "video-slash"}
    end
  end

  def ordering_title
    case order_by_key
    when "date_desc"
      "Newest first"
    when "date_asc"
      "Oldest first"
    when "ranked"
      "Relevance"
    end
  end

  def resource_icon(resource)
    case resource["type"]
    when "write-up", "blog", "article" then "pen-to-square"
    when "source-code", "code", "repo" then "code"
    when "github" then "github"
    when "documentation", "docs" then "book"
    when "slides", "presentation" then "presentation-screen"
    when "video" then "video"
    when "podcast", "audio" then "podcast"
    when "gem", "library" then "gem"
    when "transcript" then "file-lines"
    when "handout" then "file-pdf"
    when "notes" then "note-sticky"
    when "photos" then "images"
    when "book" then "book"
    else "link"
    end
  end

  def resource_display_title(resource)
    resource["title"].presence || resource["name"]
  end

  def resource_domain(resource)
    URI.parse(resource["url"]).host
  rescue URI::InvalidURIError
    resource["url"]
  end

  def talk_transcript_snippet(talk)
    highlight = talk.highlight_result&.find { |result| result["field"] == "transcript_text" }

    highlight && highlight["snippet"]
  end

  def slides_external_link(slides_url)
    host = URI(slides_url).host
    link_to "See Slides on #{host}", sanitize_url(slides_url), target: "_blank", class: "btn btn-primary mt-6"
  rescue URI::InvalidURIError
    nil
  end

  def google_slides_embed_url(slides_url)
    return nil if slides_url.blank?

    uri = URI(slides_url)
    return nil unless uri.host == "docs.google.com"
    return nil unless uri.path.start_with?("/presentation/")

    parts = uri.path.split("/").reject(&:empty?)
    if %w[edit view pub embed].include?(parts.last)
      parts[-1] = "embed"
    else
      parts << "embed"
    end
    "https://docs.google.com/#{parts.join("/")}"
  rescue URI::InvalidURIError
    nil
  end

  def transcript_language_label(talk_transcript)
    name = Language.find(talk_transcript.language)&.english_name || talk_transcript.language.upcase

    if talk_transcript.translated
      "#{name} (auto-translated)"
    elsif talk_transcript.auto_generated
      "#{name} (auto-generated)"
    else
      name
    end
  end

  def transcript_shows_hours?(cue_list)
    cue_list.cues.last&.start_time_in_seconds.to_i >= 3600
  end

  def formatted_cue_timestamp(cue, show_hours:)
    minutes, seconds = cue.start_time_in_seconds.divmod(60)

    if show_hours
      hours, minutes = minutes.divmod(60)
      format("%d:%02d:%02d", hours, minutes, seconds)
    else
      format("%02d:%02d", minutes, seconds)
    end
  end
end
