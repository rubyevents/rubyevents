require "test_helper"

class Events::CFPControllerTest < ActionDispatch::IntegrationTest
  setup do
    @event = events(:future_conference)
    @cfp = @event.cfps.first
  end

  test "marks the CFP tab as upcoming when the CFP has not opened yet" do
    @cfp.update!(open_date: 1.week.from_now, close_date: 2.weeks.from_now)

    get event_cfp_index_path(@event)

    assert_select "a.tab", text: /CFP\s+\(upcoming\)/
    assert_select "a.tab", text: /\(open\)/, count: 0
  end

  test "marks the CFP tab as open when the CFP is open" do
    @cfp.update!(open_date: 1.week.ago, close_date: 1.week.from_now)

    get event_cfp_index_path(@event)

    assert_select "a.tab", text: /CFP\s+\(open\)/
  end

  test "shows no status on the CFP tab when the CFP is closed" do
    @cfp.update!(open_date: 2.weeks.ago, close_date: 1.week.ago)

    get event_cfp_index_path(@event)

    assert_select "a.tab", text: /\A\s*CFP\s*\z/
  end
end
