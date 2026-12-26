# frozen_string_literal: true

class EventSeries::MeetupLocations < ActiveRecord::AssociatedObject
  # Meetups without a venue.yml only have city-level coordinates, which would
  # pile every such meetup onto the city centre, so they are left off the map.
  def markers(meetups = record.meetups)
    meetups
      .filter_map { |meetup| [meetup, meetup.venue] if venue_with_coordinates?(meetup.venue) }
      .group_by { |_meetup, venue| [venue.latitude.to_f.round(5), venue.longitude.to_f.round(5)] }
      .map { |(latitude, longitude), entries| marker(latitude, longitude, entries) }
      .sort_by { |marker| -marker[:meetups].size }
  end

  private

  def venue_with_coordinates?(venue)
    venue.exist? && venue.latitude.present? && venue.longitude.present?
  end

  def marker(latitude, longitude, entries)
    entries = entries.sort_by { |meetup, _venue| meetup.start_date }.reverse
    latest_venue = entries.first.last

    {
      latitude: latitude,
      longitude: longitude,
      names: entries.map { |_meetup, venue| venue.name }.compact_blank.uniq,
      address: latest_venue.display_address,
      meetups: entries.map { |meetup, _venue| meetup_data(meetup) }
    }
  end

  def meetup_data(meetup)
    {
      name: meetup.name,
      date: meetup.start_date.to_fs(:long),
      url: Router.event_path(meetup),
      upcoming: meetup.upcoming?
    }
  end
end
