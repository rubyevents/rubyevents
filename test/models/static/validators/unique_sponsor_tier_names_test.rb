# frozen_string_literal: true

require "test_helper"

class Static::Validators::UniqueSponsorTierNamesTest < ActiveSupport::TestCase
  test "does not return errors for distinct tier names" do
    with_temp_tiers(["Gold Sponsor", "Silver Sponsor"]) do |path|
      assert_empty Static::Validators::UniqueSponsorTierNames.new(file_path: path).errors
    end
  end

  test "returns an error for each repeat of a tier name" do
    with_temp_tiers(["Gold Sponsor", "Drinkup Sponsor", "Silver Sponsor", "Drinkup Sponsor", "Drinkup Sponsor"]) do |path|
      errors = Static::Validators::UniqueSponsorTierNames.new(file_path: path).errors
      first_line = File.readlines(path).index { |line| line.match?(/name: "?Drinkup Sponsor/) } + 1

      assert_equal 2, errors.size
      errors.each do |error|
        assert_match(/tier name "Drinkup Sponsor" is already used by the tier on line #{first_line}/, error.message)
      end
    end
  end

  test "is not applicable to event.yml" do
    file = Dir.glob(Rails.root.join("data/**/event.yml")).first

    assert_not Static::Validators::UniqueSponsorTierNames.new(file_path: file).applicable?
  end

  private

  def with_temp_tiers(names)
    dir = Dir.mktmpdir
    path = File.join(dir, "data", "rubyconf", "2025", "sponsors.yml")
    tiers = names.each_with_index.map do |name, index|
      {"name" => name, "level" => index + 1, "sponsors" => [{"name" => "Acme #{index}", "slug" => "acme-#{index}", "website" => "https://acme.com"}]}
    end

    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, Yerba::Document.from([{"tiers" => tiers}]).to_s)

    yield path
  ensure
    FileUtils.rm_rf(dir)
  end
end
