# == Schema Information
#
# Table name: cfps
# Database name: primary
#
#  id              :integer          not null, primary key
#  close_at        :datetime
#  close_date      :date
#  link            :string
#  name            :string
#  open_at         :datetime
#  open_date       :date
#  time_zone       :string
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  event_id        :integer          indexed
#  event_series_id :integer          indexed
#
# Indexes
#
#  index_cfps_on_event_id         (event_id)
#  index_cfps_on_event_series_id  (event_series_id)
#
# Foreign Keys
#
#  event_id         (event_id => events.id)
#  event_series_id  (event_series_id => event_series.id)
#
class CFP < ApplicationRecord
  include SeriesOrEventOwned

  # A CFP closes at close_at when the organizers published a closing time,
  # otherwise at the end of close_date.
  scope :open, -> {
    where("cfps.close_date IS NULL OR cfps.close_date > :today OR (cfps.close_date = :today AND (cfps.close_at IS NULL OR cfps.close_at > :now))", today: Date.today, now: Time.current)
  }
  scope :closed, -> {
    where("cfps.close_date < :today OR (cfps.close_date = :today AND cfps.close_at <= :now)", today: Date.today, now: Time.current)
  }
  scope :with_dates, -> { where.not(open_date: nil).where.not(close_date: nil) }

  # Turns a YYYY-MM-DD date and an HH:MM time into a Time in the given zone.
  def self.local_time(date, time, zone)
    return if date.blank? || time.blank? || zone.blank?

    ActiveSupport::TimeZone[zone]&.parse("#{date} #{time}")
  end

  def open?
    return false if closed?
    return false if future?

    open_ended? || close_date.present?
  end

  def open_ended?
    close_date.blank?
  end

  def closed?
    return Time.current >= close_at if close_at.present?

    close_date.present? && Date.today > close_date
  end

  def future?
    return Time.current < open_at if open_at.present?

    open_date.present? && Date.today < open_date
  end

  def past?
    closed?
  end

  def status
    if future?
      :pending
    elsif open?
      :open
    else
      :closed
    end
  end

  def days_remaining
    return nil if close_date.blank?
    return nil if closed?

    (close_date - Date.today).to_i
  end

  def days_until_open
    return nil if open_date.blank?
    return nil if open?
    return nil if past?

    (open_date - Date.today).to_i
  end

  def days_since_close
    return nil if close_date.blank?
    return nil if future?
    return nil if open?

    (Date.current - close_date).to_i
  end

  def present?
    link.present?
  end

  def formatted_open_date
    format_date_and_time(open_date, open_at)
  end

  def formatted_close_date
    format_date_and_time(close_date, close_at)
  end

  def to_ical
    Icalendar::Event.new.tap do |cal_event|
      cal_event.uid = "RUBYEVENTS-CFP-#{id}"
      cal_event.last_modified = updated_at
      cal_event.dtstart = open_at.present? ? Icalendar::Values::DateTime.new(open_at.utc, "tzid" => "UTC") : Icalendar::Values::Date.new(open_date)
      cal_event.dtend = close_at.present? ? Icalendar::Values::DateTime.new(close_at.utc, "tzid" => "UTC") : Icalendar::Values::Date.new(close_date + 1.day)
      cal_event.summary = "#{owner.name} - #{name.presence || "Call for Proposals"}"
      cal_event.url = link
    end
  end

  private

  def format_date_and_time(date, time)
    return I18n.l(date, default: "unknown") if time.blank?

    local = time.in_time_zone(time_zone.presence || "UTC")

    "#{I18n.l(local.to_date)} at #{local.strftime("%H:%M %Z")}"
  end
end
