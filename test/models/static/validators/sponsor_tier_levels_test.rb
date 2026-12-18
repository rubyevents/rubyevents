# frozen_string_literal: true

require "test_helper"

class Static::Validators::SponsorTierLevelsTest < ActiveSupport::TestCase
  test "applicable? returns true for sponsors.yml" do
    with_temp_levels([1]) do |path|
      assert Static::Validators::SponsorTierLevels.new(file_path: path).applicable?
    end
  end

  test "applicable? returns false for event.yml" do
    file = Dir.glob(Rails.root.join("data/**/event.yml")).first

    assert_not Static::Validators::SponsorTierLevels.new(file_path: file).applicable?
  end

  test "expected_levels fills missing levels, closes gaps and keeps a first level of 0" do
    v = Static::Validators::SponsorTierLevels
    assert_equal [1, 2, 3], v.expected_levels([1, 2, 3])
    assert_equal [0, 1, 2], v.expected_levels([0, 1, 2])
    assert_equal [1, 2, 3, 3, 3], v.expected_levels([1, 2, 3, 3, 3])
    assert_equal [1, 2, 3, 4], v.expected_levels([1, 2, 3, 5])
    assert_equal [1, 2, 3], v.expected_levels([3, 4, 5])
    assert_equal [1, 1, 1, 2, 3], v.expected_levels([1, nil, nil, 2, 3])
    assert_equal [1], v.expected_levels([nil])
    assert_equal [], v.expected_levels([])
    assert_nil v.expected_levels([2, 1])
  end

  test "does not return errors for levels that step by 1" do
    with_temp_levels([0, 1, 2, 2, 3]) do |path|
      assert_empty Static::Validators::SponsorTierLevels.new(file_path: path).errors
    end
  end

  test "returns an error for each missing or skipped level" do
    with_temp_levels([1, nil, 3, 3, 5]) do |path|
      errors = Static::Validators::SponsorTierLevels.new(file_path: path).errors

      assert_equal 4, errors.size
      assert_match(/tier "Tier 1" has no level, it should be 1/, errors[0].message)
      assert_match(/tier "Tier 2" has level 3, it should be 2/, errors[1].message)
      assert_match(/tier "Tier 3" has level 3, it should be 2/, errors[2].message)
      assert_match(/tier "Tier 4" has level 5, it should be 3/, errors[3].message)
    end
  end

  test "returns one error without a fix when the levels go down" do
    with_temp_levels([1, 3, 2]) do |path|
      validator = Static::Validators::SponsorTierLevels.new(file_path: path)

      assert_equal 1, validator.errors.size
      assert_match(/tier "Tier 2" has level 2, lower than the tier before it/, validator.errors.first.message)
      assert_nil validator.fix
    end
  end

  test "fixes levels and adds missing ones before the sponsors" do
    with_temp_levels([2, nil, 4, 4, 7]) do |path|
      result = Static::Validators::SponsorTierLevels.new(file_path: path).fix

      assert_equal({changed: 5, file_path: path}, result)

      tiers = Yerba.parse_file(path)["[0].tiers[]"]
      assert_equal [1, 1, 2, 2, 3], tiers.map { |tier| tier.value_at("level") }
      assert_equal ["name", "level", "sponsors"], tiers[1].keys
      assert_empty Static::Validators::SponsorTierLevels.new(file_path: path).errors
    end
  end

  test "does not save the file when no levels need fixing" do
    with_temp_levels([1, 2]) do |path|
      original_content = File.read(path)

      assert_nil Static::Validators::SponsorTierLevels.new(file_path: path).fix

      assert_equal original_content, File.read(path)
    end
  end

  private

  def with_temp_levels(levels)
    dir = Dir.mktmpdir
    path = File.join(dir, "data", "rubyconf", "2025", "sponsors.yml")
    tiers = levels.each_with_index.map do |level, index|
      {"name" => "Tier #{index}", "level" => level, "sponsors" => [{"name" => "Acme #{index}", "slug" => "acme-#{index}", "website" => "https://acme.com"}]}.compact
    end

    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, Yerba::Document.from([{"tiers" => tiers}]).to_s)

    yield path
  ensure
    FileUtils.rm_rf(dir)
  end
end
