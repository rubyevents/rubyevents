require "test_helper"

class ListEventCfpsToolTest < ActiveSupport::TestCase
  include StaticDataSandbox

  test "returns CFP information without using the database" do
    with_event([{"name" => "Call for Proposals", "link" => "https://cfp.example.com", "open_date" => "2024-01-01", "close_date" => "2024-02-01"}]) do
      result = assert_no_queries { ListEventCfpsTool.new.execute(event: "testconf-2024") }

      assert_equal(
        {
          event: "TestConf 2024",
          cfp_file: "data/testconf/testconf-2024/cfp.yml",
          cfps: [{name: "Call for Proposals", link: "https://cfp.example.com", open_date: "2024-01-01", close_date: "2024-02-01", status: "closed"}]
        },
        result
      )
    end
  end

  test "returns every CFP of an event" do
    with_event([{"name" => "Main CFP", "link" => "https://cfp.example.com"}, {"name" => "Lightning Talks", "link" => "https://lightning.example.com"}]) do
      result = ListEventCfpsTool.new.execute(event: "testconf-2024")

      assert_equal ["Main CFP", "Lightning Talks"], result[:cfps].pluck(:name)
    end
  end

  test "returns no CFPs when the event has no CFP file" do
    with_event do
      result = ListEventCfpsTool.new.execute(event: "testconf-2024")

      assert_equal({event: "TestConf 2024", cfps: [], message: "No CFPs found for this event"}, result)
    end
  end

  test "returns an error when the event is not found" do
    with_event do
      result = ListEventCfpsTool.new.execute(event: "non-existent-event")

      assert_equal({error: "Event 'non-existent-event' not found. Use search_events to find its slug."}, result)
    end
  end

  test "finds the event by title and by part of its title" do
    with_event do
      assert_equal "TestConf 2024", ListEventCfpsTool.new.execute(event: "TestConf 2024")[:event]
      assert_equal "TestConf 2024", ListEventCfpsTool.new.execute(event: "conf 20")[:event]
    end
  end

  test "status is upcoming when open_date is in the future" do
    assert_equal "upcoming", status_for("open_date" => "2099-01-01", "close_date" => "2099-02-01")
  end

  test "status is open when today is between open and close dates" do
    assert_equal "open", status_for("open_date" => 10.days.ago.to_date.to_s, "close_date" => 10.days.from_now.to_date.to_s)
  end

  test "status is open when only open_date is set and it is in the past" do
    assert_equal "open", status_for("open_date" => "2020-01-01")
  end

  test "status is unknown when no dates are set" do
    assert_equal "unknown", status_for({})
  end

  private

  def status_for(dates)
    with_event([{"name" => "CFP", "link" => "https://cfp.example.com", **dates}]) do
      return ListEventCfpsTool.new.execute(event: "testconf-2024")[:cfps].first[:status]
    end
  end

  def with_event(cfps = nil)
    with_static_data_dir do |root|
      directory = File.join(root, "data/testconf/testconf-2024")
      FileUtils.mkdir_p(directory)
      File.write(File.join(root, "data/testconf/series.yml"), Yerba::Document.from({"name" => "TestConf", "kind" => "conference"}).to_s)
      File.write(File.join(directory, "event.yml"), Yerba::Document.from({"id" => "testconf-2024", "title" => "TestConf 2024", "kind" => "conference"}).to_s)
      File.write(File.join(directory, "cfp.yml"), Yerba::Document.from(cfps).to_s) if cfps

      yield
    end
  end
end
