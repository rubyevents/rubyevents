# frozen_string_literal: true

require "test_helper"

class Static::Validators::CFPTimesTest < ActiveSupport::TestCase
  test "applicable? returns false for a non-cfp.yml file" do
    file = Dir.glob(Rails.root.join("data/**/event.yml")).first

    assert_not Static::Validators::CFPTimes.new(file_path: file).applicable?
  end

  test "returns empty errors when the times fall on their dates" do
    yaml = <<~YAML
      ---
      - link: "https://cfp.example.com"
        open_date: "2026-03-01"
        opens_at: "2026-03-01T09:00:00+09:00"
        close_date: "2026-05-01"
        closes_at: "2026-05-01T23:59:00+09:00"
    YAML

    with_temp_cfp_yaml(yaml) do |path|
      assert_empty Static::Validators::CFPTimes.new(file_path: path).errors
    end
  end

  test "compares the date in the time's own offset" do
    yaml = <<~YAML
      ---
      - link: "https://cfp.example.com"
        close_date: "2026-05-01"
        closes_at: "2026-05-01T23:59:00-12:00"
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

  test "returns an error when closes_at falls on another day than close_date" do
    yaml = <<~YAML
      ---
      - link: "https://cfp.example.com"
        close_date: "2026-05-01"
        closes_at: "2026-05-02T00:30:00+09:00"
    YAML

    with_temp_cfp_yaml(yaml) do |path|
      errors = Static::Validators::CFPTimes.new(file_path: path).errors

      assert_equal 1, errors.size
      assert_match %(closes_at "2026-05-02T00:30:00+09:00" falls on 2026-05-02, but close_date is "2026-05-01"), errors.first.message
      assert_equal 4, errors.first.line
    end
  end

  test "returns an error for closes_at without close_date" do
    yaml = <<~YAML
      ---
      - link: "https://cfp.example.com"
        open_date: "2026-03-01"
        closes_at: "2026-05-01T23:59:00+09:00"
    YAML

    with_temp_cfp_yaml(yaml) do |path|
      errors = Static::Validators::CFPTimes.new(file_path: path).errors

      assert_equal 1, errors.size
      assert_match %(closes_at "2026-05-01T23:59:00+09:00" needs close_date), errors.first.message
    end
  end

  test "returns an error for opens_at on another day than open_date" do
    yaml = <<~YAML
      ---
      - link: "https://cfp.example.com"
        open_date: "2026-03-01"
        opens_at: "2026-03-02T09:00:00+09:00"
    YAML

    with_temp_cfp_yaml(yaml) do |path|
      errors = Static::Validators::CFPTimes.new(file_path: path).errors

      assert_equal 1, errors.size
      assert_match %(opens_at "2026-03-02T09:00:00+09:00" falls on 2026-03-02, but open_date is "2026-03-01"), errors.first.message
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
