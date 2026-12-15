class Profiles::WrappedController < ApplicationController
  include ProfileData
  include EventMapMarkers

  before_action :set_wrapped_year
  before_action :check_wrapped_access, only: [:index, :card, :og_image]
  before_action :require_owner, only: [:toggle_visibility, :generate_card, :regenerate_card]

  def index
    @is_owner = @user == Current.user

    # Use shared data service for card data (also used by rake task)
    @wrapped_data = User::WrappedData.new(@user)
    @watched_talks_in_year = @user.watched_talks
      .includes(talk: [:event, :speakers, :approved_topics])
      .where(watched_at: @year_range)
      .order(watched_at: :asc)

    # Card data from shared service
    @total_talks_watched = @wrapped_data.locals[:total_talks_watched]
    @total_watch_time_seconds = @wrapped_data.locals[:total_watch_time_seconds]
    @total_watch_time_hours = @wrapped_data.locals[:total_watch_time_hours]
    @events_attended_in_year = @wrapped_data.locals[:events_attended_in_year]
    @talks_given_in_year = @wrapped_data.locals[:talks_given_in_year]
    @countries_visited = @wrapped_data.locals[:countries_visited]
    @top_topics = @wrapped_data.locals[:top_topics]
    @top_speakers = @wrapped_data.locals[:top_speakers]
    @favorite_speaker = @wrapped_data.locals[:favorite_speaker]
    @total_views_on_talks = @wrapped_data.locals[:total_views_on_talks]
    @involvements_in_year = @wrapped_data.locals[:involvements_in_year]
    @personality = @wrapped_data.locals[:personality]

    # Additional view-specific data (not in shared service)
    @top_events = @watched_talks_in_year
      .map { |wt| wt.talk.event }
      .compact
      .tally
      .sort_by { |_, count| -count }
      .first(5)

    @languages_watched = @watched_talks_in_year
      .map { |wt| wt.talk.language }
      .compact
      .tally
      .sort_by { |_, count| -count }
      .first(5)
      .map { |code, count| [Language.by_code(code) || code, count] }

    @monthly_breakdown = @watched_talks_in_year
      .group_by { |wt| wt.watched_at.month }
      .transform_values(&:count)

    @most_active_month = @monthly_breakdown.max_by { |_, count| count }&.first
    @weekday_breakdown = @watched_talks_in_year
      .group_by { |wt| wt.watched_at.wday }
      .transform_values(&:count)
    @most_active_weekday = @weekday_breakdown.max_by { |_, count| count }&.first

    @talk_kinds = @watched_talks_in_year
      .map { |wt| wt.talk.kind }
      .compact
      .tally
      .sort_by { |_, count| -count }

    @watched_on_breakdown = @watched_talks_in_year
      .group_by { |wt| wt.watched_on.presence || "rubyevents" }
      .transform_values(&:count)
      .sort_by { |_, count| -count }

    @content_mix = top_breakdown(@talk_kinds.map { |kind, count| [Talk::KIND_LABELS[kind.to_s] || kind.to_s.humanize, count] })
    @watched_on_mix = top_breakdown(@watched_on_breakdown.map { |key, count| [WatchedTalk::WATCHED_ON_OPTIONS.dig(key, :label) || key.humanize, count] })

    @bookmarks_in_year = WatchListTalk
      .joins(:watch_list)
      .where(watch_lists: {user_id: @user.id})
      .count

    @days_at_events = @events_attended_in_year.sum do |event|
      ((event.end_date || event.start_date) - event.start_date).to_i + 1
    end

    @events_as_speaker = @user.event_participations
      .speaker
      .joins(:event)
      .where(events: {start_date: @year_range})
      .count

    @events_as_attendee = @user.event_participations
      .attendee
      .joins(:event)
      .where(events: {start_date: @year_range})
      .count

    @event_roles_by_id = @user.event_participations
      .going
      .joins(:event)
      .where(events: {start_date: @year_range})
      .pluck(:event_id, :role)
      .to_h

    @talks_given_in_year = @user.kept_talks
      .includes(:event)
      .where(date: @year_range)
      .order(date: :asc)

    @total_likes_on_talks = @talks_given_in_year.distinct(false).sum(:like_count)

    regular_duration = @talks_given_in_year.where.not(video_provider: "parent").distinct(false).sum(:duration_in_seconds)
    subtalks_duration = @talks_given_in_year
      .where(video_provider: "parent")
      .where.not(start_seconds: nil)
      .where.not(end_seconds: nil)
      .sum("end_seconds - start_seconds")

    @total_speaking_minutes = ((regular_duration + subtalks_duration) / 60.0).round

    if @talks_given_in_year.any?
      talk_ids = @talks_given_in_year.pluck(:id)

      @talk_watchers_count = User
        .joins(:watched_talks)
        .where(watched_talks: {talk_id: talk_ids})
        .where.not(id: @user.id)
        .where.not("LOWER(users.name) IN (?)", ["tbd", "todo", "tba", "speaker tbd", "speaker tba"])
        .distinct
        .count

    else
      @talk_watchers_count = 0
    end

    all_stamps = Static::Stamp.for(events: @events_attended_in_year)
    event_stamps = @events_attended_in_year.flat_map { |event| Static::Stamp.for_event(event) }
    all_stamps = (all_stamps + event_stamps).uniq(&:code)

    @country_stamps = all_stamps.select(&:has_country?)
    @event_stamps = all_stamps.select(&:has_event?)
    @achievement_stamps = []

    if @events_as_speaker.positive? && Static::Stamp.conference_speaker_stamp
      @achievement_stamps << Static::Stamp.conference_speaker_stamp
    end

    if @user.event_participations.joins(:event).speaker.where(events: {kind: :meetup, start_date: @year_range}).exists? && Static::Stamp.meetup_speaker_stamp
      @achievement_stamps << Static::Stamp.meetup_speaker_stamp
    end

    if @events_attended_in_year.any? && Static::Stamp.attend_one_event_stamp
      @achievement_stamps << Static::Stamp.attend_one_event_stamp
    end

    @stamps_earned = (@country_stamps + @event_stamps + @achievement_stamps).uniq(&:code)

    @event_map_markers = event_map_markers(@events_attended_in_year)

    @speakers_discovered = @watched_talks_in_year
      .flat_map { |wt| wt.talk.speakers }
      .compact
      .uniq
      .count

    completed_talks_count = @watched_talks_in_year.count(&:watched?)
    @completion_rate = @total_talks_watched.positive? ? ((completed_talks_count.to_f / @total_talks_watched) * 100).round : 0

    @is_contributor = @user.contributor?
    @contributor = @user.contributor
    @has_passport = @user.ruby_passport_claimed?
    @passports = @user.passports

    @involvements_by_role = @involvements_in_year.group_by(&:role)

    @share_url = profile_wrapped_index_url(profile_slug: @user.to_param)

    unless @user.wrapped_cards_current?
      GenerateWrappedScreenshotJob.perform_later(@user)
    end

    @wrapped_locals = wrapped_locals

    set_wrapped_meta_tags

    render layout: "wrapped"
  end

  def card
    @watched_talks_in_year = @user.watched_talks.where(watched_at: @year_range)
    @total_talks_watched = @watched_talks_in_year.count
    @total_watch_time_seconds = @watched_talks_in_year.sum(&:progress_seconds)
    @total_watch_time_hours = (@total_watch_time_seconds / 3600.0).round(1)

    @events_attended_in_year = @user.attended_events.where(start_date: @year_range)
    @talks_given_in_year = @user.kept_talks.where(date: @year_range)
    @countries_visited = @events_attended_in_year.map(&:country).compact.uniq

    @top_topics = @watched_talks_in_year
      .includes(talk: :approved_topics)
      .flat_map { |wt| wt.talk.approved_topics }
      .compact
      .tally
      .sort_by { |_, count| -count }
      .first(3)

    @personality = determine_personality
    @share_url = profile_wrapped_index_url(profile_slug: @user.to_param)

    render layout: "wrapped"
  end

  def toggle_visibility
    @user.toggle_wrapped_public!

    @is_owner = true

    @watched_talks_in_year = @user.watched_talks.where(watched_at: @year_range)
    @total_talks_watched = @watched_talks_in_year.count
    @events_attended_in_year = @user.attended_events.where(start_date: @year_range)
    @talks_given_in_year = @user.kept_talks.where(date: @year_range)
    @countries_visited = @events_attended_in_year.map(&:country).compact.uniq
    @share_url = profile_wrapped_index_url(profile_slug: @user.to_param)

    respond_to do |format|
      format.html { redirect_to profile_wrapped_index_path(profile_slug: @user.slug) }
      format.turbo_stream { render turbo_stream: turbo_stream.replace("wrapped-share", partial: "profiles/wrapped/share", locals: wrapped_locals) }
    end
  end

  def og_image
    unless @user.wrapped_card_horizontal_current?
      generator = User::WrappedScreenshotGenerator.new(@user, orientation: :horizontal)
      generator.save_to_storage
      @user.reload
    end

    if @user.wrapped_card_horizontal_current?
      redirect_to rails_blob_url(@user.wrapped_card_horizontal), allow_other_host: true
    else
      head :internal_server_error
    end
  end

  def generate_card
    orientation = params[:orientation]&.to_sym || :vertical
    current = (orientation == :horizontal) ? @user.wrapped_card_horizontal_current? : @user.wrapped_card_current?

    unless current
      generator = User::WrappedScreenshotGenerator.new(@user, orientation: orientation)
      generator.save_to_storage
      @user.reload
      current = (orientation == :horizontal) ? @user.wrapped_card_horizontal_current? : @user.wrapped_card_current?
    end

    if current
      attachment = (orientation == :horizontal) ? @user.wrapped_card_horizontal : @user.wrapped_card
      redirect_to rails_blob_path(attachment, disposition: "attachment")
    else
      redirect_to profile_wrapped_index_path(profile_slug: @user.to_param), alert: "Failed to generate card. Please try again."
    end
  end

  def regenerate_card
    User::WrappedScreenshotGenerator.generate_all(@user)
    @user.reload

    if @user.wrapped_cards_current?
      redirect_to profile_wrapped_index_path(profile_slug: @user.to_param), notice: "Your Wrapped cards have been regenerated."
    else
      redirect_to profile_wrapped_index_path(profile_slug: @user.to_param), alert: "Failed to regenerate your Wrapped cards. Please try again."
    end
  rescue => e
    Rails.logger.error("Regenerate wrapped cards failed: #{e.message}")
    redirect_to profile_wrapped_index_path(profile_slug: @user.to_param), alert: "Failed to regenerate your Wrapped cards. Please try again."
  end

  private

  def set_wrapped_year
    wrapped = Wrapped.current
    @year = wrapped.year
    @year_range = wrapped.range
  end

  def set_wrapped_meta_tags
    description = "See #{@user.name}'s #{@year} Ruby Events Wrapped!"
    title = "#{@user.name}'s #{@year} Wrapped - RubyEvents.org"
    image_url = og_image_profile_wrapped_index_url(profile_slug: @user.to_param)
    page_url = profile_wrapped_index_url(profile_slug: @user.to_param)

    set_meta_tags(
      title: title,
      description: description,
      og: {
        title: title,
        description: description,
        image: image_url,
        type: "website",
        url: page_url
      },
      twitter: {
        title: title,
        description: description,
        image: image_url,
        card: "summary_large_image"
      }
    )
  end

  def top_breakdown(entries)
    top = entries.first(3)
    other_count = entries.drop(3).sum { |_, count| count }
    top << ["Other", other_count] if other_count.positive?
    top
  end

  def determine_personality
    return "Ruby Explorer" if @top_topics.empty?

    all_topic_names = @top_topics.map { |topic, _| topic.name.downcase }

    personality_matches = {
      "Hotwire Hero" => %w[hotwire turbo stimulus turbo-native],
      "Frontend Artisan" => %w[javascript css frontend ui vue react angular viewcomponent],
      "Testing Guru" => %w[testing test-driven rspec minitest capybara vcr],
      "Performance Optimizer" => %w[performance optimization caching benchmarking memory profiling],
      "Security Champion" => %w[security authentication authorization encryption vulnerability],
      "Data Architect" => %w[postgresql database sql activerecord mysql sqlite redis elasticsearch],
      "API Artisan" => %w[api graphql rest grpc json],
      "DevOps Pioneer" => %w[devops deployment docker kubernetes aws heroku kamal ci/cd],
      "Architecture Astronaut" => %w[architecture microservices monolith modular design-patterns solid],
      "Ruby Internist" => %w[ruby-vm ruby-internals yjit garbage-collection jruby truffleruby mruby parser ast],
      "Concurrency Connoisseur" => %w[concurrency async threading ractor fiber sidekiq background],
      "AI Adventurer" => %w[machine-learning artificial-intelligence ai llm openai langchain],
      "Community Champion" => %w[open-source community mentorship diversity inclusion],
      "Growth Mindset" => %w[career-development personal-development leadership team-building mentorship],
      "Code Craftsperson" => %w[refactoring code-quality clean-code debugging error-handling]
    }

    personality_matches.each do |personality, keywords|
      if all_topic_names.any? { |topic| keywords.any? { |keyword| topic.include?(keyword) } }
        return personality
      end
    end

    top_topic = @top_topics.first&.first&.name&.downcase

    case top_topic
    when /rails/
      "Rails Enthusiast"
    when /developer.?experience|dx/
      "DX Advocate"
    when /web/
      "Web Developer"
    when /software/
      "Software Craftsperson"
    when /gem/
      "Gem Hunter"
    when /debug/
      "Bug Squasher"
    when /learn|education|teach/
      "Eternal Learner"
    when /startup|entrepreneur|business/
      "Ruby Entrepreneur"
    when /legacy|maintain/
      "Legacy Whisperer"
    when /mobile|ios|android/
      "Mobile Maverick"
    when /real.?time|websocket|action.?cable/
      "Real-Time Ranger"
    when /background|job|queue|sidekiq/
      "Background Boss"
    when /monolith|majestic/
      "Monolith Master"
    else
      "Rubyist"
    end
  end

  def check_wrapped_access
    is_owner = @user == Current.user
    is_admin = Current.user&.admin?

    unless is_owner || is_admin || @user.wrapped_public?
      render "private", layout: "wrapped"
    end
  end

  def require_owner
    unless @user == Current.user || Current.user&.admin?
      redirect_to profile_path(@user), alert: "You can only change your own wrapped visibility"
    end
  end

  def wrapped_locals
    {
      user: @user,
      year: @year,
      is_owner: @is_owner,
      total_talks_watched: @total_talks_watched,
      total_watch_time_hours: @total_watch_time_hours,
      total_watch_time_seconds: @total_watch_time_seconds,
      events_attended_in_year: @events_attended_in_year,
      days_at_events: @days_at_events || 0,
      event_roles_by_id: @event_roles_by_id || {},
      talks_given_in_year: @talks_given_in_year,
      countries_visited: @countries_visited,
      top_topics: @top_topics,
      top_speakers: @top_speakers,
      favorite_speaker: @favorite_speaker,
      top_events: @top_events,
      languages_watched: @languages_watched,
      most_active_month: @most_active_month,
      most_active_weekday: @most_active_weekday,
      weekday_breakdown: @weekday_breakdown,
      content_mix: @content_mix,
      watched_on_mix: @watched_on_mix,
      bookmarks_in_year: @bookmarks_in_year,
      events_as_speaker: @events_as_speaker,
      events_as_attendee: @events_as_attendee,
      total_views_on_talks: @total_views_on_talks,
      total_likes_on_talks: @total_likes_on_talks,
      total_speaking_minutes: @total_speaking_minutes,
      talk_watchers_count: @talk_watchers_count,
      country_stamps: @country_stamps,
      event_stamps: @event_stamps,
      achievement_stamps: @achievement_stamps,
      stamps_earned: @stamps_earned,
      event_map_markers: @event_map_markers,
      personality: @personality,
      speakers_discovered: @speakers_discovered,
      completion_rate: @completion_rate,
      is_contributor: @is_contributor,
      contributor: @contributor,
      has_passport: @has_passport,
      passports: @passports,
      involvements_in_year: @involvements_in_year,
      involvements_by_role: @involvements_by_role,
      title: @wrapped_data&.locals&.dig(:title),
      stats: @wrapped_data&.locals&.dig(:stats) || [],
      share_url: @share_url
    }
  end
end
