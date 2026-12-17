# The pages that show the record of a change: its own page, and the pages of its event, series and speakers that list it.
# Records are looked up in the database as they are now, so removed records only contribute the pages of their parents.
#
class DataChange::UrlPaths
  def initialize(change)
    @change = change
  end

  def to_a
    paths.compact.uniq
  end

  private

  attr_reader :change

  def paths
    case change.record_type
    when "Static::Talk" then talk_paths
    when "Static::Event" then event_paths(change.current_key)
    when "Static::EventSeries" then series_paths(change.current_key)
    when "Static::Venue" then event_page(:event_venue_path, change.current_key)
    when "Static::Schedule" then event_page(:event_schedules_path, change.current_key)
    when "Static::Schedule::Day" then schedule_day_paths
    when "Static::CFP" then [*event_page(:event_cfp_index_path, scope), Router.cfp_index_path]
    when "Static::SeriesCFP" then [*series_paths(scope), Router.cfp_index_path]
    when "Static::Involvement" then [*event_page(:event_involvements_path, scope), *profile_paths(names("users"))]
    when "Static::SeriesInvolvement" then [*series_paths(scope), *profile_paths(names("users"))]
    when "Static::Sponsor", "Static::SeriesSponsor", "Static::Sponsor::Tier" then sponsor_paths
    when "Static::Sponsor::Entry" then [*sponsor_paths, organization_path]
    when "Static::Speaker" then profile_paths_for_users([speaker_user])
    when "Static::City" then city_path
    when "Static::Topic" then topic_path
    else []
    end
  end

  def talk_paths
    talk = ::Talk.includes(:event, :parent_talk, :users).find_by(static_id: change.current_key)
    events = [talk&.event&.slug, *values("event_id")].compact.uniq

    [
      (Router.talk_path(talk) if talk),
      (Router.talk_path(talk.parent_talk) if talk&.parent_talk),
      *events.flat_map { |slug| [*event_page(:event_path, slug), *event_page(:event_talks_path, slug)] },
      *profile_paths_for_users(talk&.users.to_a),
      *profile_paths(names("speakers"))
    ]
  end

  def event_paths(slug)
    event = ::Event.includes(:series).find_by(slug: slug)
    return [] unless event

    [Router.event_path(event), Router.series_path(event.series)]
  end

  def series_paths(slug)
    series = ::EventSeries.find_by(slug: slug)

    series ? [Router.series_path(series)] : []
  end

  def event_page(helper, slug)
    event = ::Event.find_by(slug: slug)

    event ? [Router.public_send(helper, event)] : []
  end

  def schedule_day_paths
    event = ::Event.find_by(slug: scope)
    return [] unless event

    [Router.event_schedules_path(event), Router.day_event_schedules_path(event, date: change.current_key.split("/").last)]
  end

  def sponsor_paths
    event_page(:event_sponsors_path, scope).presence || series_paths(scope)
  end

  def organization_path
    organization = ::Organization.find_by_slug_or_alias(change.current_key.split("/", 2).last)

    Router.organization_path(organization) if organization
  end

  def city_path
    city = ::City.find_by(slug: change.current_key)

    Router.city_path(city) if city
  end

  def topic_path
    topic = ::Topic.find_by(slug: change.current_key.parameterize)

    Router.topic_path(topic) if topic
  end

  def speaker_user
    speaker = Static::Speaker.find_by(slug: change.current_key)
    github = speaker&.github.presence || values("github").find(&:present?)

    (::User.find_by_github_handle(github) if github) || ::User.find_by_slug_or_alias(change.current_key)
  end

  def profile_paths(names)
    profile_paths_for_users(names.map { |name| ::User.find_by_name_or_alias(name) })
  end

  def profile_paths_for_users(users)
    users.compact.map { |user| Router.profile_path(user) }
  end

  def names(field)
    values(field).flat_map { |value| Array(value) }.filter_map { |value| value.is_a?(Hash) ? value["name"] : value }.select { |name| name.is_a?(String) }
  end

  def values(field)
    if change.field == field
      [change.previous_value, change.new_value].compact
    elsif change.field.nil?
      [change.previous_value, change.new_value].compact.filter_map { |value| value[field] if value.is_a?(Hash) }
    else
      []
    end
  end

  def scope
    change.current_key.split("/").first
  end
end
