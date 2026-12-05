# frozen_string_literal: true

require "test_helper"

class Static::Validators::EventDescriptionLengthTest < ActiveSupport::TestCase
  test "applicable? returns false for a non-event.yml file" do
    file = Dir.glob(Rails.root.join("data/**/videos.yml")).first
    validator = Static::Validators::EventDescriptionLength.new(file_path: file)

    assert_not validator.applicable?
  end

  test "returns empty errors when there is no description" do
    with_temp_event_yaml(event_yaml("conference", nil)) do |path|
      assert_empty Static::Validators::EventDescriptionLength.new(file_path: path).errors
    end
  end

  test "returns empty errors for a description at the maximum length" do
    with_temp_event_yaml(event_yaml("conference", "a" * Static::Validators::EventDescriptionLength::MAXIMUM)) do |path|
      assert_empty Static::Validators::EventDescriptionLength.new(file_path: path).errors
    end
  end

  test "returns an error for a conference description over the maximum length" do
    with_temp_event_yaml(event_yaml("conference", "a" * 351)) do |path|
      errors = Static::Validators::EventDescriptionLength.new(file_path: path).errors

      assert_equal 1, errors.size
      assert_match "description is 351 characters long", errors.first.message
      assert_equal 5, errors.first.line
    end
  end

  test "ignores long meetup descriptions, which render as their own section" do
    with_temp_event_yaml(event_yaml("meetup", "a" * 2000)) do |path|
      assert_empty Static::Validators::EventDescriptionLength.new(file_path: path).errors
    end
  end

  private

  def event_yaml(kind, description)
    yaml = <<~YAML
      ---
      id: "testconf-2025"
      title: "TestConf 2025"
      kind: "#{kind}"
    YAML

    yaml += %(description: "#{description}"\n) if description
    yaml
  end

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
