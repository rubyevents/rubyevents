class Organization::WrappedData
  attr_reader :organization, :year, :year_range

  def initialize(organization, year: Wrapped.current.year)
    @organization = organization
    @year = year
    @year_range = Date.new(year, 1, 1).all_year
  end

  # Locals expected by organizations/wrapped/pages/_summary_card_horizontal.
  def locals
    {
      organization: organization,
      year: year,
      sponsored_events: sponsored_events,
      total_events_sponsored: total_events_sponsored,
      countries_sponsored: countries_sponsored,
      talks_at_sponsored_events: talks_at_sponsored_events,
      speakers_at_sponsored_events: speakers_at_sponsored_events,
      years_supporting: years_supporting
    }
  end

  def sponsored_events
    @sponsored_events ||= organization.events
      .where(start_date: year_range)
      .includes(:series)
      .order(start_date: :asc)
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
    @sponsor_tiers ||= Sponsor
      .where(organization: organization)
      .joins(:event)
      .where(events: {start_date: year_range})
      .group(:tier)
      .count
      .sort_by { |_, count| -count }
  end

  def involved_events
    @involved_events ||= organization.involved_events
      .where(start_date: year_range)
      .includes(:series)
      .order(start_date: :asc)
  end

  def involvements
    @involvements ||= organization.event_involvements
      .joins(:event)
      .where(events: {start_date: year_range})
      .includes(:event)
  end

  def involvements_by_role
    @involvements_by_role ||= involvements.group_by(&:role)
  end

  def years_supporting
    first_year = organization.events.minimum(:start_date)&.year
    first_year ? (year - first_year + 1) : 1
  end
end
