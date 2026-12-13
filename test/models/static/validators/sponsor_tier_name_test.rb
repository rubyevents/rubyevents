# frozen_string_literal: true

require "test_helper"

class Static::Validators::SponsorTierNameTest < ActiveSupport::TestCase
  test "applicable? returns true for sponsors.yml" do
    with_temp_tiers(["Gold Sponsor"]) do |path|
      assert Static::Validators::SponsorTierName.new(file_path: path).applicable?
    end
  end

  test "applicable? returns false for event.yml" do
    file = Dir.glob(Rails.root.join("data/**/event.yml")).first

    assert_not Static::Validators::SponsorTierName.new(file_path: file).applicable?
  end

  test "normalize singularizes the role and ends the name in one" do
    v = Static::Validators::SponsorTierName
    assert_equal "Gold Sponsor", v.normalize("Gold")
    assert_equal "Gold Sponsor", v.normalize("Gold Sponsors")
    assert_equal "Gold Sponsor", v.normalize("Gold Sponsor")
    assert_equal "Media Partner", v.normalize("Media Partners")
    assert_equal "Speaker Supporter", v.normalize("Speaker Supporters")
    assert_equal "Co-Sponsor", v.normalize("Co-Sponsors")
    assert_equal "Friend", v.normalize("Friends")
    assert_equal "Level 1 Sponsor", v.normalize("Level 1")
    assert_equal "Sponsor", v.normalize("Sponsors")
    assert_equal "Sponsor", v.normalize(nil)
  end

  test "normalize keeps the form of the words before the role" do
    v = Static::Validators::SponsorTierName
    assert_equal "Drinks Sponsor", v.normalize("Drinks Sponsor")
    assert_equal "Food & Drinks Sponsor", v.normalize("Food & Drinks")
    assert_equal "Media Sponsor", v.normalize("Media")
    assert_equal "Rails Girls Sponsor", v.normalize("Rails Girls")
    assert_equal "Bring a Friend Sponsor", v.normalize("Bring a Friend Sponsor")
    assert_equal "Lightning Talks Sponsor", v.normalize("Lightning Talks Sponsors")
  end

  test "does not return errors for normalized tier names" do
    with_temp_tiers(["Gold Sponsor", "Media Partner", "Sponsor"]) do |path|
      assert_empty Static::Validators::SponsorTierName.new(file_path: path).errors
    end
  end

  test "returns an error for each tier name that is not normalized" do
    with_temp_tiers(["Sponsors", "Gold Sponsors", "Partners", nil, "Gold", "Silver Sponsor"]) do |path|
      errors = Static::Validators::SponsorTierName.new(file_path: path).errors

      assert_equal 5, errors.size
      assert_match(/tier name "Sponsors" should be "Sponsor"/, errors[0].message)
      assert_match(/tier name "Gold Sponsors" should be "Gold Sponsor"/, errors[1].message)
      assert_match(/tier name "Partners" should be "Partner"/, errors[2].message)
      assert_match(/tier has no name, it should be "Sponsor"/, errors[3].message)
      assert_match(/tier name "Gold" should be "Gold Sponsor"/, errors[4].message)
    end
  end

  test "fixes tier names and names tiers without a name Sponsor" do
    with_temp_tiers(["Gold Sponsors", "Silver", "Media Partners", "Sponsors", nil]) do |path|
      result = Static::Validators::SponsorTierName.new(file_path: path).fix

      assert_equal({changed: 5, file_path: path}, result)

      tiers = Yerba.parse_file(path)["[0].tiers[]"]
      assert_equal ["Gold Sponsor", "Silver Sponsor", "Media Partner", "Sponsor", "Sponsor"], tiers.map { |tier| tier.value_at("name") }
      assert_equal ["name", "level", "sponsors"], tiers.last.keys
    end
  end

  test "does not save the file when no tier names need fixing" do
    with_temp_tiers(["Gold Sponsor", "Sponsor"]) do |path|
      original_content = File.read(path)

      assert_nil Static::Validators::SponsorTierName.new(file_path: path).fix

      assert_equal original_content, File.read(path)
    end
  end

  private

  def with_temp_tiers(names)
    dir = Dir.mktmpdir
    path = File.join(dir, "data", "rubyconf", "2025", "sponsors.yml")
    tiers = names.each_with_index.map do |name, index|
      {"name" => name, "level" => index + 1, "sponsors" => [{"name" => "Acme #{index}", "slug" => "acme-#{index}", "website" => "https://acme.com"}]}.compact
    end

    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, [{"tiers" => tiers}].to_yaml)

    yield path
  ensure
    FileUtils.rm_rf(dir)
  end
end
