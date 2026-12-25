# frozen_string_literal: true

require "test_helper"

class Static::Validators::DuplicateYouTubeChannelsTest < ActiveSupport::TestCase
  include StaticDataSandbox

  SERIES_CHANNEL = {"id" => "UCseries", "name" => "TestConf"}.freeze
  EVENT_CHANNEL = {"id" => "UCevent", "name" => "TestConf 2025"}.freeze

  test "returns empty errors when the event channels differ from the series" do
    with_temp_series([SERIES_CHANNEL], [EVENT_CHANNEL]) do |path|
      assert_empty Static::Validators::DuplicateYouTubeChannels.new(file_path: path).errors
    end
  end

  test "flags a channel that is already defined in series.yml, with commands that work in the printed order" do
    with_temp_series([SERIES_CHANNEL, EVENT_CHANNEL], [SERIES_CHANNEL, EVENT_CHANNEL]) do |path|
      errors = Static::Validators::DuplicateYouTubeChannels.new(file_path: path).errors

      assert_equal 2, errors.size
      assert_includes errors.first.message, %(channel "UCevent")
      assert_includes errors.first.message, %("youtube_channels[1]")
      assert_includes errors.last.message, %(channel "UCseries")
      assert_includes errors.last.message, %(yerba delete #{path} "youtube_channels" &&)
    end
  end

  test "fix removes the duplicated channels and keeps the others" do
    with_temp_series([SERIES_CHANNEL], [SERIES_CHANNEL, EVENT_CHANNEL]) do |path|
      result = Static::Validators::DuplicateYouTubeChannels.new(file_path: path).fix

      assert_equal 1, result[:changed]
      assert_equal ["UCevent"], Yerba.parse_file(path).to_h["youtube_channels"].map { |channel| channel["id"] }
      assert_empty Static::Validators::DuplicateYouTubeChannels.new(file_path: path).errors
    end
  end

  test "fix removes the youtube_channels key when every channel is a duplicate" do
    with_temp_series([SERIES_CHANNEL], [SERIES_CHANNEL]) do |path|
      assert_equal 1, Static::Validators::DuplicateYouTubeChannels.new(file_path: path).fix[:changed]
      assert_not_includes File.read(path), "youtube_channels"
    end
  end

  private

  def with_temp_series(series_channels, event_channels)
    with_static_data_dir do |dir|
      series_path = File.join(dir, "data", "testconf", "series.yml")
      path = File.join(dir, "data", "testconf", "testconf-2025", "event.yml")
      FileUtils.mkdir_p(File.dirname(path))

      File.write(series_path, Yerba::Document.from({"id" => "testconf", "name" => "TestConf", "youtube_channels" => series_channels}).to_s)
      File.write(path, Yerba::Document.from({"id" => "testconf-2025", "title" => "TestConf 2025", "youtube_channels" => event_channels}).to_s)

      yield path
    end
  end
end
