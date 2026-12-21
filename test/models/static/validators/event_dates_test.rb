# frozen_string_literal: true

require "test_helper"

class Static::Validators::EventDatesTest < ActiveSupport::TestCase
  VALID_EVENT_FILE = Rails.root.join("data/helveticruby/helveticruby-2025/event.yml").to_s

  test "applicable? returns true for an event.yml file" do
    validator = Static::Validators::EventDates.new(file_path: VALID_EVENT_FILE)
    assert validator.applicable?
  end

  test "applicable? returns false for a non-event.yml file" do
    file = Dir.glob(Rails.root.join("data/**/videos.yml")).first
    validator = Static::Validators::EventDates.new(file_path: file)
    assert_not validator.applicable?
  end

  test "applicable? returns false for a non-existent file" do
    validator = Static::Validators::EventDates.new(file_path: "/nonexistent/event.yml")
    assert_not validator.applicable?
  end

  test "returns empty errors for a valid conference event with dates" do
    validator = Static::Validators::EventDates.new(file_path: VALID_EVENT_FILE)
    assert_empty validator.errors
  end

  test "returns errors for a meetup event without dates" do
    yaml = Yerba::Document.from({"id" => "my-meetup", "name" => "My Meetup", "kind" => "meetup"}).to_s
    with_temp_event_yaml(yaml) do |path|
      validator = Static::Validators::EventDates.new(file_path: path)
      assert_equal 2, validator.errors.size
    end
  end

  test "returns error when start_date is missing for non-meetup" do
    yaml = {"name" => "RubyConf", "kind" => "conference", "end_date" => "2025-11-15"}.to_yaml
    with_temp_event_yaml(yaml) do |path|
      validator = Static::Validators::EventDates.new(file_path: path)
      assert validator.errors.any? { |e| e.to_h["message"].include?("start_date") }
    end
  end

  test "returns error when end_date is missing for non-meetup" do
    yaml = {"name" => "RubyConf", "kind" => "conference", "start_date" => "2025-11-13"}.to_yaml
    with_temp_event_yaml(yaml) do |path|
      validator = Static::Validators::EventDates.new(file_path: path)
      assert validator.errors.any? { |e| e.to_h["message"].include?("end_date") }
    end
  end

  test "returns two errors when both dates are missing for non-meetup" do
    yaml = {"name" => "RubyConf", "kind" => "conference"}.to_yaml
    with_temp_event_yaml(yaml) do |path|
      validator = Static::Validators::EventDates.new(file_path: path)
      assert_equal 2, validator.errors.count
    end
  end

  test "errors are Static::Validators::Error objects" do
    yaml = {"name" => "RubyConf", "kind" => "conference"}.to_yaml
    with_temp_event_yaml(yaml) do |path|
      validator = Static::Validators::EventDates.new(file_path: path)
      assert validator.errors.all? { |e| e.is_a?(Static::Validators::Error) }
    end
  end

  test "returns an error for a placeholder date" do
    yaml = Yerba::Document.from({"name" => "RubyConf", "kind" => "conference", "start_date" => "2017-xx-xx", "end_date" => "2017-11-15"}).to_s

    with_temp_event_yaml(yaml) do |path|
      errors = Static::Validators::EventDates.new(file_path: path).errors

      assert_equal 1, errors.size
      assert_includes errors.first.message, %(start_date "2017-xx-xx" is not a date)
    end
  end

  test "returns an error for a date that doesn't exist" do
    yaml = Yerba::Document.from({"name" => "RubyConf", "kind" => "conference", "start_date" => "2025-02-30", "end_date" => "2025-02-30"}).to_s

    with_temp_event_yaml(yaml) do |path|
      assert_equal 2, Static::Validators::EventDates.new(file_path: path).errors.size
    end
  end

  test "accepts start_time and end_time on a one-day event" do
    yaml = Yerba::Document.from({"id" => "2025", "kind" => "meetup", "start_date" => "2025-11-12", "end_date" => "2025-11-12", "start_time" => "18:30", "end_time" => "21:00"}).to_s
    with_temp_event_yaml(yaml) do |path|
      assert_empty Static::Validators::EventDates.new(file_path: path).errors
    end
  end

  test "flags start_time and end_time on a multi-day event" do
    yaml = Yerba::Document.from({"id" => "2025", "kind" => "conference", "start_date" => "2025-11-12", "end_date" => "2025-11-14", "start_time" => "09:00", "end_time" => "18:00"}).to_s
    with_temp_event_yaml(yaml) do |path|
      errors = Static::Validators::EventDates.new(file_path: path).errors

      assert_equal 2, errors.size
      assert_includes errors.first.message, "start_time is only for one-day events, this one runs from 2025-11-12 to 2025-11-14"
      assert_includes errors.last.message, "end_time is only for one-day events"
    end
  end

  test "returns no continuity errors when pre_date <= start_date <= end_date <= post_date" do
    yaml = Yerba::Document.from({
      "id" => "2025",
      "kind" => "conference",
      "pre_date" => "2025-11-10",
      "start_date" => "2025-11-12",
      "end_date" => "2025-11-13",
      "post_date" => "2025-11-14"
    }).to_s

    with_temp_event_yaml(yaml) do |path|
      assert_empty Static::Validators::EventDates.new(file_path: path).errors
    end
  end

  test "returns no continuity errors when pre_date and post_date are absent" do
    yaml = Yerba::Document.from({
      "id" => "2025",
      "kind" => "conference",
      "start_date" => "2025-11-12",
      "end_date" => "2025-11-13"
    }).to_s

    with_temp_event_yaml(yaml) do |path|
      assert_empty Static::Validators::EventDates.new(file_path: path).errors
    end
  end

  test "returns error when pre_date is the same day as start_date" do
    yaml = Yerba::Document.from({
      "id" => "2025",
      "kind" => "conference",
      "pre_date" => "2025-11-12",
      "start_date" => "2025-11-12",
      "end_date" => "2025-11-13"
    }).to_s

    with_temp_event_yaml(yaml) do |path|
      errors = Static::Validators::EventDates.new(file_path: path).errors

      assert_equal 1, errors.size
      assert_includes errors.first.message, "pre_date (2025-11-12) must be before start_date (2025-11-12)"
    end
  end

  test "returns error when start_date is after end_date" do
    yaml = Yerba::Document.from({
      "id" => "2025",
      "kind" => "conference",
      "start_date" => "2025-11-14",
      "end_date" => "2025-11-12"
    }).to_s

    with_temp_event_yaml(yaml) do |path|
      errors = Static::Validators::EventDates.new(file_path: path).errors

      assert_equal 1, errors.size
      assert_includes errors.first.message, "start_date (2025-11-14) must be on or before end_date (2025-11-12)"
    end
  end

  test "returns error when end_date is after post_date" do
    yaml = Yerba::Document.from({
      "id" => "2025",
      "kind" => "conference",
      "start_date" => "2025-11-12",
      "end_date" => "2025-11-15",
      "post_date" => "2025-11-14"
    }).to_s

    with_temp_event_yaml(yaml) do |path|
      errors = Static::Validators::EventDates.new(file_path: path).errors

      assert_equal 1, errors.size
      assert_includes errors.first.message, "end_date (2025-11-15) must be before post_date (2025-11-14)"
    end
  end

  test "returns multiple continuity errors when several date relationships are wrong" do
    yaml = Yerba::Document.from({
      "id" => "2025",
      "kind" => "conference",
      "pre_date" => "2025-11-13",
      "start_date" => "2025-11-12",
      "end_date" => "2025-11-15",
      "post_date" => "2025-11-14"
    }).to_s

    with_temp_event_yaml(yaml) do |path|
      errors = Static::Validators::EventDates.new(file_path: path).errors

      assert_equal 2, errors.size
      assert_includes errors.first.message, "pre_date (2025-11-13) must be before start_date (2025-11-12)"
      assert_includes errors.last.message, "end_date (2025-11-15) must be before post_date (2025-11-14)"
    end
  end

  private

  def with_temp_event_yaml(yaml_content)
    dir = Dir.mktmpdir
    path = File.join(dir, "data", "testconf", "2025", "event.yml")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, yaml_content)
    yield path
  ensure
    FileUtils.rm_rf(dir)
  end
end
