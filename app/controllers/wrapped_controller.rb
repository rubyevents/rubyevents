class WrappedController < ApplicationController
  skip_before_action :authenticate_user!
  before_action :authenticate_user!, only: [:audit]
  layout "application"

  def index
    @year = Wrapped.current.year
    @year_range = Wrapped.current.range

    @next_year = Wrapped.next.year
    @next_year_range = Wrapped.next.range

    @wrapped_cached_data = Rails.cache.fetch("wrapped:#{@year}:data", expires_in: 12.hours) do
      {
        talks_held: Talk.where(date: @year_range).distinct.count,
        talks_published: Talk.where(published_at: @year_range).distinct.count,
        total_conferences: Event.ruby_focused.where(start_date: @year_range, kind: :conference).count,
        meetup_events: Event.ruby_focused.where(start_date: @year_range, kind: :meetup).count,
        total_speakers: User.joins(:talks).where(talks: {date: @year_range}).distinct.count,
        total_hours: (Talk.where(published_at: @year_range).sum(:duration_in_seconds) / 3600.0).round,
        talks_with_slides: Talk.where(date: @year_range).where.not(slides_url: [nil, ""]).count,
        events_by_sessions_slugs: events_by_sessions.pluck(:slug),
        events_by_attendees_slugs: events_by_attendees.pluck(:slug),
        country_codes_with_events: country_codes_with_events,
        most_watched_talks_slugs: most_watched_talks_slugs,
        new_speakers: new_speakers,
        languages: languages,
        passports_issued: ConnectedAccount.passport.where(created_at: @year_range).count,
        unique_supporting_organizations: unique_supporting_organizations,
        event_participations: EventParticipation.going.joins(:event).where(events: {start_date: @year_range}).count,
        people_involved: people_involved,
        total_talks_watched: WatchedTalk.where(watched_at: @year_range).count,
        new_users: ConnectedAccount.github.where(created_at: @year_range).count,
        total_rubyists: User.count,
        rubyist_countries: rubyist_countries,
        total_visits: total_visits,
        total_page_views: total_page_views,
        passport_countries: passport_countries,
        next_year_conferences: Event.ruby_focused.where(start_date: @next_year_range, kind: :conference).count,
        next_year_meetups: Event.ruby_focused.where(start_date: @next_year_range, kind: :meetup).count,
        next_year_talks: Talk.where(date: @next_year_range).count,
        open_cfps: open_cfps,
        top_organizations_slugs: top_organizations_slugs
      }
    end

    # Leave this uncached, so users can make theirs public and see it on the /wrapped page immediately
    @public_users = User
      .with_public_wrapped
      .where.not("LOWER(users.name) IN (?)", ["tbd", "todo", "tba", "speaker tbd", "speaker tba"])
      .order(updated_at: :desc)
      .limit(100)
      .sample(35)

    @talks_held = @wrapped_cached_data[:talks_held]
    @talks_published = @wrapped_cached_data[:talks_published]
    @total_conferences = @wrapped_cached_data[:total_conferences]
    @meetup_events = @wrapped_cached_data[:meetup_events].to_i
    @total_speakers = @wrapped_cached_data[:total_speakers]
    @total_hours = @wrapped_cached_data[:total_hours]
    @talks_with_slides = @wrapped_cached_data[:talks_with_slides]

    @events_by_sessions = events_by_sessions

    @events_by_attendees = events_by_attendees

    @countries_with_events = @wrapped_cached_data[:country_codes_with_events]
      .filter_map { |code| Country.find_by(country_code: code) }

    @most_watched_talks = Talk
      .where(slug: @wrapped_cached_data[:most_watched_talks_slugs])
      .includes(:speakers, :event)
      .sort_by { |talk| @wrapped_cached_data[:most_watched_talks_slugs].index(talk.slug) }

    @new_speakers = @wrapped_cached_data[:new_speakers]

    @languages = @wrapped_cached_data[:languages]

    @passports_issued = @wrapped_cached_data[:passports_issued]

    @unique_supporting_organizations = @wrapped_cached_data[:unique_supporting_organizations]

    @event_participations = @wrapped_cached_data[:event_participations]

    # @event_involvements = EventInvolvement
    # .joins(:event)
    # .where(events: {start_date: @year_range})
    # .count

    @people_involved = @wrapped_cached_data[:people_involved]

    @total_talks_watched = @wrapped_cached_data[:total_talks_watched]

    @new_users = @wrapped_cached_data[:new_users]

    @total_rubyists = @wrapped_cached_data[:total_rubyists]
    # Snapshot checked against GitHub on 2026-12-13: merged PRs in @year,
    # their distinct authors, and authors with no merged PR before @year.
    @github_contributors = 115
    @new_github_contributors = 84
    @github_pr_count = 924
    @stamps_added = 19

    @rubyist_countries = @wrapped_cached_data[:rubyist_countries]

    # @monthly_visits = Rollup
    #   .where(time: @year_range, interval: "month")
    #   .where(name: "ahoy_visits")
    #   .order(:time)
    #   .pluck(:time, :value)
    #   .map { |time, value| [time.strftime("%b"), value] }

    @total_visits = @wrapped_cached_data[:total_visits]

    @total_page_views = @wrapped_cached_data[:total_page_views]

    @page_views_per_visit = if @total_visits.to_i.positive?
      (@total_page_views.to_f / @total_visits).round(1)
    else
      0.0
    end

    @passport_countries = @wrapped_cached_data[:passport_countries].to_i

    # next_year_events = Event.where(start_date: @next_year_range).count
    @next_year_conferences = @wrapped_cached_data[:next_year_conferences]
    @next_year_meetups = @wrapped_cached_data[:next_year_meetups].to_i
    @next_year_talks = @wrapped_cached_data[:next_year_talks]

    @open_cfps = @wrapped_cached_data[:open_cfps]

    @top_organizations = Organization.where(slug: @wrapped_cached_data[:top_organizations_slugs])
      .sort_by { |org| @wrapped_cached_data[:top_organizations_slugs].index(org.slug) }

    set_wrapped_meta_tags
  end

  # GET /wrapped/audit
  def audit
    @year = Wrapped.current.year
    @year_range = Date.new(@year).all_year

    base_scope = Event.not_meetup.ruby_focused.canonical

    @events = base_scope
      .includes(:series)
      .where(start_date: @year_range)
      .order(start_date: :asc)
      .reject(&:cancelled_or_inactive?)

    @events_by_month = @events.group_by { |e| e.start_date&.month }

    @attended_event_ids = Set.new
    @event_participations = {}

    if Current.user
      Current.user.event_participations
        .joins(:event)
        .where(events: {start_date: @year_range})
        .each do |participation|
          @attended_event_ids << participation.event_id
          @event_participations[participation.event_id] = participation
        end
    end

    set_wrapped_audit_meta_tags
  end

  private

  def set_wrapped_meta_tags
    title = "RubyEvents.org #{@year} Wrapped"
    description = "#{@year} in review. Explore the Ruby community's year!"
    image_url = view_context.image_url("og/wrapped-#{@year}.png")

    set_meta_tags(
      title: title,
      description: description,
      og: {
        title: title,
        description: description,
        image: image_url,
        type: "website",
        url: wrapped_url
      },
      twitter: {
        title: title,
        description: description,
        image: image_url,
        card: "summary_large_image"
      }
    )
  end

  def set_wrapped_audit_meta_tags
    title = "#{@year} Event Audit - RubyEvents.org"
    description = "Mark your attendance at Ruby events in #{@year}"

    set_meta_tags(
      title: title,
      description: description,
      og: {
        title: title,
        description: description,
        type: "website",
        url: wrapped_audit_url(year: @year)
      }
    )
  end

  def find_country_from_location(location_string)
    return nil if location_string.blank?

    country = Country.find(location_string)
    return country if country.present?

    location_string.split(",").each do |part|
      country = Country.find(part.strip)
      return country if country.present?
    end

    nil
  end

  def country_codes_with_events
    Event
      .where(start_date: @year_range)
      .where.not(country_code: nil)
      .distinct
      .pluck(:country_code)
  end

  def events_by_attendees
    events_by_attendees_source = @wrapped_cached_data&.dig(:events_by_attendees_slugs) ? Event.where(slug: @wrapped_cached_data[:events_by_attendees_slugs]) : Event
    @events_by_attendees = events_by_attendees_source
      .where(start_date: @year_range)
      .joins(:event_participations)
      .merge(EventParticipation.going)
      .group(:id)
      .select("events.*, COUNT(event_participations.id) as attendees_count")
      .order("COUNT(event_participations.id) DESC")
      .limit(5)
  end

  def events_by_sessions
    events_by_sessions_source = @wrapped_cached_data&.dig(:events_by_sessions_slugs) ? Event.where(slug: @wrapped_cached_data[:events_by_sessions_slugs]) : Event
    @events_by_sessions = events_by_sessions_source
      .where(start_date: @year_range)
      .joins(:talks)
      .group(:id)
      .select("events.*, COUNT(talks.id) as talks_count")
      .order("COUNT(talks.id) DESC")
      .limit(5)
  end

  def languages
    Talk
      .where(date: @year_range)
      .where.not(language: nil)
      .group(:language)
      .count
      .sort_by { |_, count| -count }
      .map { |code, count| [Language.by_code(code) || code, count] }
  end

  def most_watched_talks_slugs
    Talk
      .joins(:watched_talks)
      .where(date: @year_range)
      .group(:id)
      .order("COUNT(watched_talks.id) DESC")
      .includes(:speakers, :event)
      .limit(10)
      .pluck(:slug)
  end

  def new_speakers
    User
      .joins(:talks)
      .where(talks: {date: @year_range})
      .where.not(id: User.joins(:talks).where(talks: {date: ...Date.new(@year, 1, 1)}).select(:id))
      .distinct
      .count
  end

  def open_cfps
    CFP
      .joins(:event)
      .where(events: {start_date: @next_year_range})
      .where("cfps.close_date IS NULL OR cfps.close_date >= ?", Date.new(@next_year, 1, 1))
      .where("cfps.open_date IS NULL OR cfps.open_date <= ?", Date.new(@next_year, 1, 1))
      .count
  end

  def people_involved
    EventInvolvement
      .joins(:event)
      .where(events: {start_date: @year_range})
      .where(involvementable_type: "User")
      .distinct
      .count(:involvementable_id)
  end

  def rubyist_countries
    User
      .where.not(location: [nil, ""])
      .distinct
      .pluck(:location)
      .filter_map { |location| find_country_from_location(location)&.alpha2 }
      .uniq
      .count
  end

  def top_organizations_slugs
    event_counts = Hash.new(0)
    supporting_organization_event_pairs.each { |organization_id, _event_id| event_counts[organization_id] += 1 }

    Organization
      .where(id: event_counts.keys)
      .sort_by { |organization| -event_counts[organization.id] }
      .first(35)
      .map(&:slug)
  end

  # Distinct (organization, event) pairs for events in the year the
  # organization sponsored or was involved with, so an event that is both
  # sponsored and involved counts once. Series-level sponsorships and
  # involvements count toward events held while their period was active.
  def supporting_organization_event_pairs
    sponsored_pairs = Sponsor
      .joins(:event)
      .where(events: {start_date: @year_range})
      .pluck(:organization_id, :event_id)

    event_involvement_pairs = EventInvolvement
      .where(involvementable_type: "Organization")
      .joins(:event)
      .where(events: {start_date: @year_range})
      .pluck(:involvementable_id, :event_id)

    series_involvement_pairs = events_within_period(
      series_level_involvements
        .joins(event_series: :events)
        .where(events: {start_date: @year_range}),
      EventInvolvement
    ).pluck(:involvementable_id, "events.id")

    series_sponsor_pairs = events_within_period(
      series_level_sponsors
        .joins(event_series: :events)
        .where(events: {start_date: @year_range}),
      Sponsor
    ).pluck(:organization_id, "events.id")

    (sponsored_pairs + event_involvement_pairs + series_involvement_pairs + series_sponsor_pairs).uniq
  end

  # Restricts a series-level sponsors/involvements join to events whose
  # start_date falls within each record's started_on/ended_on period
  # (either bound may be open).
  def events_within_period(relation, model)
    table = model.arel_table
    events = Event.arel_table

    relation
      .where(table[:started_on].eq(nil).or(events[:start_date].gteq(table[:started_on])))
      .where(table[:ended_on].eq(nil).or(events[:start_date].lteq(table[:ended_on])))
  end

  def series_level_involvements
    involvements = EventInvolvement
      .where(involvementable_type: "Organization", event_id: nil)
      .where.not(event_series_id: nil)

    involvements
      .merge(involvements.where(started_on: nil).or(involvements.where(started_on: ..@year_range.end)))
      .merge(involvements.where(ended_on: nil).or(involvements.where(ended_on: @year_range.begin..)))
  end

  def series_level_sponsors
    sponsors = Sponsor
      .where(event_id: nil)
      .where.not(event_series_id: nil)

    sponsors
      .merge(sponsors.where(started_on: nil).or(sponsors.where(started_on: ..@year_range.end)))
      .merge(sponsors.where(ended_on: nil).or(sponsors.where(ended_on: @year_range.begin..)))
  end

  def total_page_views
    Rollup
      .where(time: @year_range, interval: "month")
      .where(name: "ahoy_events")
      .sum(:value)
      .to_i
  end

  def total_visits
    Rollup
      .where(time: @year_range, interval: "month")
      .where(name: "ahoy_visits")
      .sum(:value)
      .to_i
  end

  def passport_countries
    EventCheckIn
      .joins(:passport, :event)
      .where(events: {start_date: @year_range})
      .where.not(events: {country_code: [nil, ""]})
      .distinct
      .count("events.country_code")
  end

  def unique_supporting_organizations
    supporting_organization_event_pairs.map(&:first).uniq.count
  end
end
