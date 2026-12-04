# frozen_string_literal: true

require "test_helper"

class Static::Validators::CFPTimesTest < ActiveSupport::TestCase
  test "applicable? returns false for a non-cfp.yml file" do
    file = Dir.glob(Rails.root.join("data/**/event.yml")).first

    assert_not Static::Validators::CFPTimes.new(file_path: file).applicable?
  end

  test "returns empty errors when times come with their dates" do
    yaml = <<~YAML
      ---
      - link: "https://cfp.example.com"
        open_date: "2026-03-01"
        open_time: "09:00"
        close_date: "2026-05-01"
        close_time: "23:59"
        timezone: "Asia/Tokyo"
    YAML

    with_temp_cfp_yaml(yaml) do |path|
      assert_empty Static::Validators::CFPTimes.new(file_path: path).errors
    end
  end

  test "returns empty errors for a CFP without times" do
    yaml = <<~YAML
      ---
      - link: "https://cfp.example.com"
        close_date: "2026-05-01"
    YAML

    with_temp_cfp_yaml(yaml) do |path|
      assert_empty Static::Validators::CFPTimes.new(file_path: path).errors
    end
  end

  test "returns an error for close_time without close_date" do
    yaml = <<~YAML
      ---
      - link: "https://cfp.example.com"
        open_date: "2026-03-01"
        close_time: "23:59"
    YAML

    with_temp_cfp_yaml(yaml) do |path|
      errors = Static::Validators::CFPTimes.new(file_path: path).errors

      assert_equal 1, errors.size
      assert_match %(close_time "23:59" needs close_date), errors.first.message
      assert_equal 4, errors.first.line
    end
  end

  test "returns an error for open_time without open_date" do
    yaml = <<~YAML
      ---
      - link: "https://cfp.example.com"
        open_time: "09:00"
        close_date: "2026-05-01"
    YAML

    with_temp_cfp_yaml(yaml) do |path|
      errors = Static::Validators::CFPTimes.new(file_path: path).errors

      assert_equal 1, errors.size
      assert_match %(open_time "09:00" needs open_date), errors.first.message
    end
  end

  private

  def with_temp_cfp_yaml(yaml_content)
    dir = Dir.mktmpdir
    path = File.join(dir, "data", "testconf", "testconf-2026", "cfp.yml")
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, yaml_content)
    yield path
  ensure
    FileUtils.rm_rf(dir)
  end
end
