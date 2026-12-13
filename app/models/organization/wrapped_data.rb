class Organization::WrappedData
  attr_reader :organization, :year, :year_range

  def initialize(organization, year: Wrapped.current.year)
    @organization = organization
    @year = year
    @year_range = Date.new(year, 1, 1).all_year
  end

  # Locals expected by organizations/wrapped/pages/_summary_card_horizontal.
  # sponsored means that an organization sponsored the event
  # involved means they were involve din organizing it
  # supported means they sponsored or were involved in organizing it
  def locals
    {
      organization: organization,
      year: year,
      supported_events: supported_events,
      supported_events_count: supported_events_count,
      countries_supported: countries_supported,
      talks_at_supported_events: talks_at_supported_events
    }
  end

  # Sponsored events plus involved events for the year, deduped by event.
  def supported_events
    @supported_events ||= (sponsored_events.to_a + involved_events.to_a)
      .uniq(&:id)
      .sort_by { |event| event.start_date }
  end

  def supported_events_count
    @supported_events_count ||= supported_events.count
  end

  def talks_at_supported_events
    @talks_at_supported_events ||= Talk
      .joins(:event)
      .where(events: {id: supported_events.map(&:id)})
      .count
  end

  def speakers_at_supported_events
    @speakers_at_supported_events ||= User
      .joins(:talks)
      .where(talks: {event_id: supported_events.map(&:id)})
      .distinct
      .count
  end

  def countries_supported
    @countries_supported ||= supported_events.map(&:country).compact.uniq
  end

  # Sponsored events for the year: events sponsored directly, plus every
  # event in the year belonging to a series the organization sponsors at
  # series level (e.g. an annual meetup sponsorship in sponsors.yml).
  def sponsored_events
    @sponsored_events ||= (event_sponsored_events.to_a + series_sponsored_events.to_a)
      .uniq(&:id)
      .sort_by { |event| event.start_date || Date.new(year, 12, 31) }
  end

  def event_sponsored_events
    organization.events
      .where(start_date: year_range)
      .includes(:series)
      .order(start_date: :asc)
  end

  def series_sponsored_events
    sponsored_event_ids = events_within_period(
      series_level_sponsors
        .joins(event_series: :events)
        .where(events: {start_date: year_range}),
      Sponsor
    ).select("events.id")

    Event
      .where(id: sponsored_event_ids)
      .includes(:series)
      .order(start_date: :asc)
  end

  # Sponsorships naming a whole series whose period overlaps the year.
  def series_level_sponsors
    @series_level_sponsors ||= begin
      sponsors = organization.sponsors
        .where(event_id: nil)
        .where.not(event_series_id: nil)

      sponsors
        .merge(sponsors.where(started_on: nil).or(sponsors.where(started_on: ..year_range.end)))
        .merge(sponsors.where(ended_on: nil).or(sponsors.where(ended_on: year_range.begin..)))
    end
  end

  def total_events_sponsored
    @total_events_sponsored ||= sponsored_events.count
  end

  def talks_at_sponsored_events
    @talks_at_sponsored_events ||= Talk
      .joins(:event)
      .where(events: {id: sponsored_events.pluck(:id)})
      .count
  end

  def speakers_at_sponsored_events
    @speakers_at_sponsored_events ||= User
      .joins(:talks)
      .where(talks: {event_id: sponsored_events.pluck(:id)})
      .distinct
      .count
  end

  def countries_sponsored
    @countries_sponsored ||= sponsored_events.map(&:country).compact.uniq
  end

  def sponsor_tiers
    @sponsor_tiers ||= begin
      event_tiers = Sponsor
        .where(organization: organization)
        .joins(:event)
        .where(events: {start_date: year_range})
        .group(:tier)
        .count

      series_tiers = events_within_period(
        series_level_sponsors
          .joins(event_series: :events)
          .where(events: {start_date: year_range}),
        Sponsor
      ).group(:tier).count

      event_tiers
        .merge(series_tiers) { |_tier, event_count, series_count| event_count + series_count }
        .sort_by { |_, count| -count }
    end
  end

  # Events the organization was involved with this year: events named
  # directly, plus every event in the year belonging to a series the
  # organization was involved with at series level.
  def involved_events
    @involved_events ||= begin
      series_involved_event_ids = events_within_period(
        series_level_involvements
          .joins(event_series: :events)
          .where(events: {start_date: year_range}),
        EventInvolvement
      ).select("events.id")

      relations = []
      relations << Event.where(id: event_level_involvements.map(&:event_id)) if event_level_involvements.any?
      relations << Event.where(id: series_involved_event_ids) if series_level_involvements.any?

      events = relations.reduce { |combined, relation| combined.or(relation) } || Event.none

      events
        .where(start_date: year_range)
        .includes(:series)
        .order(start_date: :asc)
    end
  end

  # Involvements active in the year: event-level involvements whose event
  # falls in the year, plus series-level involvements whose period overlaps
  # the year, ordered by when the involvement happened.
  def involvements
    @involvements ||= (event_level_involvements.to_a + series_level_involvements.to_a)
      .sort_by { |involvement| involvement.event&.start_date || involvement.started_on }
  end

  # Involvements naming a single event that falls in the year.
  def event_level_involvements
    @event_level_involvements ||= organization.event_involvements
      .joins(:event)
      .where(events: {start_date: year_range})
      .includes(:event)
  end

  # Involvements naming a whole series (e.g. meetup organizer, with no
  # single event) whose period overlaps the year.
  def series_level_involvements
    @series_level_involvements ||= begin
      series_involvements = organization.event_involvements
        .where(event_id: nil)
        .where.not(event_series_id: nil)

      series_involvements
        .merge(series_involvements.where(started_on: nil).or(series_involvements.where(started_on: ..year_range.end)))
        .merge(series_involvements.where(ended_on: nil).or(series_involvements.where(ended_on: year_range.begin..)))
        .includes(:event_series)
    end
  end

  def involvements_by_role
    @involvements_by_role ||= involvements.group_by(&:role)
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
end
