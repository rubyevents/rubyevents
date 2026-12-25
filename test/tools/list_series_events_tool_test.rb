require "test_helper"

class ListSeriesEventsToolTest < ActiveSupport::TestCase
  include StaticDataSandbox

  test "returns the events of a series, newest first" do
    with_series do
      result = ListSeriesEventsTool.new.execute(event_series: "testconf")

      assert_equal "testconf", result[:series_slug]
      assert_equal "TestConf", result[:series_name]
      assert_equal 2, result[:total_count]
      assert_equal ["testconf-2025", "testconf-2024"], result[:events].pluck(:slug)
      assert_equal "data/testconf/testconf-2025/videos.yml", result[:events].first[:videos_file]
    end
  end

  test "finds a series by part of its name" do
    with_series do
      assert_equal "testconf", ListSeriesEventsTool.new.execute(event_series: "Test")[:series_slug]
    end
  end

  test "returns an error when the series is not found" do
    with_series do
      assert_equal({error: "Event series 'nope' not found. Use search_event_series to find its slug."}, ListSeriesEventsTool.new.execute(event_series: "nope"))
    end
  end

  private

  def with_series
    with_static_data_dir do |root|
      FileUtils.mkdir_p(File.join(root, "data/testconf"))
      File.write(File.join(root, "data/testconf/series.yml"), <<~YAML)
        ---
        id: "testconf"
        name: "TestConf"
        kind: "conference"
      YAML

      [2024, 2025].each do |year|
        directory = File.join(root, "data/testconf/testconf-#{year}")
        FileUtils.mkdir_p(directory)
        File.write(File.join(directory, "event.yml"), <<~YAML)
          ---
          id: "testconf-#{year}"
          title: "TestConf #{year}"
          kind: "conference"
          start_date: "#{year}-05-01"
          end_date: "#{year}-05-02"
        YAML
      end

      yield
    end
  end
end
