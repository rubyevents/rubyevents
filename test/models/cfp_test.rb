require "test_helper"

class CFPTest < ActiveSupport::TestCase
  setup do
    @cfp = cfps(:one)
  end

  test "to_ical returns an Icalendar::Event" do
    assert_kind_of Icalendar::Event, @cfp.to_ical
  end

  test "to_ical sets uid with CFP prefix" do
    assert_equal "RUBYEVENTS-CFP-#{@cfp.id}", @cfp.to_ical.uid.to_s
  end

  test "to_ical sets summary with event name and cfp name" do
    assert_equal "Future Conference - Future Conference 2024 CFP", @cfp.to_ical.summary.to_s
  end

  test "to_ical uses generic summary when cfp has no name" do
    @cfp.update!(name: nil)

    assert_equal "Future Conference - Call for Proposals", @cfp.to_ical.summary.to_s
  end

  test "to_ical sets dtstart to open_date and dtend to close_date plus one day" do
    ical = @cfp.to_ical.to_ical

    assert_includes ical, "DTSTART;VALUE=DATE:#{@cfp.open_date.strftime("%Y%m%d")}"
    assert_includes ical, "DTEND;VALUE=DATE:#{(@cfp.close_date + 1.day).strftime("%Y%m%d")}"
  end

  test "to_ical sets url to cfp link" do
    assert_equal "https://www.futureconference.com/cfp", @cfp.to_ical.url.to_s
  end

  test "with_dates scope includes cfps with both open and close dates" do
    assert_includes CFP.with_dates, @cfp
  end

  test "with_dates scope excludes cfps missing open_date" do
    @cfp.update_column(:open_date, nil)

    assert_not_includes CFP.with_dates, @cfp
  end

  test "with_dates scope excludes cfps missing close_date" do
    @cfp.update_column(:close_date, nil)

    assert_not_includes CFP.with_dates, @cfp
  end

  test "closed? uses closes_at when the CFP has a closing time" do
    cfp = CFP.new(close_date: Date.new(2026, 5, 1), closes_at: Time.utc(2026, 5, 1, 14, 59), utc_offset: "+09:00")

    travel_to Time.utc(2026, 5, 1, 14, 58) do
      assert_not cfp.closed?
      assert cfp.open?
    end

    travel_to Time.utc(2026, 5, 1, 15, 0) do
      assert cfp.closed?
      assert_not cfp.open?
    end
  end

  test "closed? falls back to the end of close_date without a closing time" do
    cfp = CFP.new(close_date: Date.new(2026, 5, 1))

    travel_to Time.utc(2026, 5, 1, 12) do
      assert_not cfp.closed?
    end

    travel_to Time.utc(2026, 5, 2, 12) do
      assert cfp.closed?
    end
  end

  test "future? uses opens_at when the CFP has an opening time" do
    cfp = CFP.new(open_date: Date.new(2026, 3, 1), opens_at: Time.utc(2026, 3, 1, 9), close_date: Date.new(2026, 5, 1))

    travel_to Time.utc(2026, 3, 1, 8, 59) do
      assert cfp.future?
    end

    travel_to Time.utc(2026, 3, 1, 9) do
      assert_not cfp.future?
      assert cfp.open?
    end
  end

  test "open and closed scopes respect closes_at on the closing day" do
    @cfp.update!(close_date: Date.new(2026, 5, 1), closes_at: Time.utc(2026, 5, 1, 12), utc_offset: "+00:00")

    travel_to Time.utc(2026, 5, 1, 11) do
      assert_includes CFP.open, @cfp
      assert_not_includes CFP.closed, @cfp
    end

    travel_to Time.utc(2026, 5, 1, 13) do
      assert_not_includes CFP.open, @cfp
      assert_includes CFP.closed, @cfp
    end
  end

  test "open scope keeps a CFP without a closing time open all of close_date" do
    @cfp.update!(close_date: Date.new(2026, 5, 1), closes_at: nil)

    travel_to Time.utc(2026, 5, 1, 12) do
      assert_includes CFP.open, @cfp
      assert_not_includes CFP.closed, @cfp
    end
  end

  test "formatted_close_date shows the closing time in the CFP's time zone" do
    cfp = CFP.new(close_date: Date.new(2026, 5, 1), closes_at: Time.utc(2026, 5, 1, 14, 59), utc_offset: "+09:00")

    assert_equal "#{I18n.l(Date.new(2026, 5, 1))} at 23:59 UTC+09:00", cfp.formatted_close_date
  end

  test "formatted_close_date shows UTC for a zero offset" do
    cfp = CFP.new(close_date: Date.new(2026, 5, 1), closes_at: Time.utc(2026, 5, 1, 12), utc_offset: "+00:00")

    assert_equal "#{I18n.l(Date.new(2026, 5, 1))} at 12:00 UTC", cfp.formatted_close_date
  end

  test "formatted_close_date shows only the date without a closing time" do
    cfp = CFP.new(close_date: Date.new(2026, 5, 1))

    assert_equal I18n.l(Date.new(2026, 5, 1)), cfp.formatted_close_date
  end

  test "to_ical uses the exact closing time when there is one" do
    @cfp.update!(closes_at: Time.utc(2026, 5, 1, 14, 59), utc_offset: "+09:00")

    assert_includes @cfp.to_ical.to_ical, "DTEND:20260501T145900Z"
  end

  test "parse_time reads an ISO 8601 time and keeps its offset" do
    time = CFP.parse_time("2026-05-01T23:59:00+09:00")

    assert_equal Time.utc(2026, 5, 1, 14, 59), time
    assert_equal "+09:00", time.formatted_offset
    assert_nil CFP.parse_time(nil)
    assert_nil CFP.parse_time("May 1st")
  end
end
