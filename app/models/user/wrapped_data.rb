# Assembles the data a user's Wrapped page and card share. Extracted
# from the controller so the rake task can build cards without a request.
class User::WrappedData
  attr_reader :user, :year, :year_range

  def initialize(user)
    @user = user
    @year = Wrapped.current.year
    @year_range = Wrapped.current.range
  end

  def locals
    @locals ||= {
      user: user,
      year: year,
      title: title,
      stats: stats,
      total_talks_watched: total_talks_watched,
      total_watch_time_seconds: total_watch_time_seconds,
      total_watch_time_hours: total_watch_time_hours,
      events_attended_in_year: events_attended_in_year,
      talks_given_in_year: talks_given_in_year,
      countries_visited: countries_visited,
      top_topics: top_topics,
      top_speakers: top_speakers,
      favorite_speaker: favorite_speaker,
      total_views_on_talks: total_views_on_talks,
      involvements_in_year: involvements_in_year,
      personality: personality
    }
  end

  # The single title shown on the card, in priority order: RubyEvents
  # Contributor, then Makes Events Happen, then Passport Holder, then
  # personality.
  def title
    title ||= "RubyEvents Contributor" if user.contributor?
    title ||= "Makes Events Happen" if involvements_in_year.any?
    title ||= "Passport Holder" if user.ruby_passport_claimed?
    title ||= personality
    title
  end

  # The top 4 stats that best represent a person, in priority order.
  # Each entry is [label, value]; entries with a zero/blank value
  # (0 talks given, not a contributor, etc.) are dropped.
  def stats
    candidates = [
      ["Event Involvements", involvements_in_year.count],
      ["Talks Given", talks_given_in_year.count],
      ["Events Attended", events_attended_in_year.count],
      ["Talks Watched", total_talks_watched],
      ["Video Views", total_views_on_talks],
      ["Hours Watched", total_watch_time_hours],
      ["Countries Visited", countries_visited.count]
    ]

    candidates
      .select { |_, value| value.present? && value.positive? }
      .first(4)
  end

  private

  def watched_talks_in_year
    @watched_talks_in_year ||= user.watched_talks
      .includes(talk: [:event, :speakers, :approved_topics])
      .where(watched_at: year_range)
  end

  def total_talks_watched
    watched_talks_in_year.count
  end

  def total_watch_time_seconds
    watched_talks_in_year.sum(&:progress_seconds)
  end

  def total_watch_time_hours
    (total_watch_time_seconds / 3600.0).round(1)
  end

  def events_attended_in_year
    @events_attended_in_year ||= user.attended_events.where(start_date: year_range)
  end

  def talks_given_in_year
    @talks_given_in_year ||= user.kept_talks.where(date: year_range)
  end

  def countries_visited
    events_attended_in_year.map(&:country).compact.uniq
  end

  def top_topics
    watched_talks_in_year
      .flat_map { |wt| wt.talk.approved_topics }
      .compact
      .reject { |topic| topic.name.downcase.in?(["ruby", "ruby on rails"]) }
      .tally
      .sort_by { |_, count| -count }
      .first(5)
  end

  def top_speakers
    watched_talks_in_year
      .flat_map { |wt| wt.talk.speakers }
      .compact
      .reject { |speaker| speaker.id == user.id }
      .tally
      .sort_by { |_, count| -count }
      .first(5)
  end

  def favorite_speaker
    top_speakers.first&.first
  end

  def total_views_on_talks
    talks_given_in_year.sum(:view_count)
  end

  def involvements_in_year
    @involvements_in_year ||= user.event_involvements
      .joins(:event)
      .where(events: {start_date: year_range})
      .includes(:event)
  end

  def personality
    return "Ruby Explorer" if top_topics.empty?

    all_topic_names = top_topics.map { |topic, _| topic.name.downcase }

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

    top_topic = top_topics.first&.first&.name&.downcase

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
end
