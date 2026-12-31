require "test_helper"

class Static::Speaker::SocialsSyncTest < ActiveSupport::TestCase
  include StaticSpeakersSandbox

  setup do
    Static::Speaker.create(name: "Socials Speaker", github: "socials-speaker", twitter: "current")
  end

  test "fills in blank socials" do
    sync = apply("bluesky" => "speaker.dev", "linkedin" => "speaker/", "mastodon" => "https://ruby.social/@speaker")

    assert_equal %w[mastodon bluesky linkedin], sync.added.map(&:field)
    assert_equal "speaker.dev", speaker.bluesky
    assert_equal "speaker", speaker.linkedin
    assert_equal "https://ruby.social/@speaker", speaker.mastodon
    assert_match(/bluesky: "?speaker\.dev/, File.read(@sandboxed_speakers_file.path))
    assert_includes sync.report, "- Socials Speaker, bluesky: `speaker.dev`"
  end

  test "decodes percent-encoded values" do
    sync = apply("linkedin" => "cezary-k%C5%82os-software")

    assert_equal "cezary-kłos-software", speaker.linkedin
    assert_includes sync.report, "- Socials Speaker, linkedin: `cezary-kłos-software`"
  end

  test "treats an encoded value as the same as the decoded one" do
    speaker["linkedin"] = "nick-flückiger"
    Static::Speaker.save!

    assert_unchanged do
      sync = apply("linkedin" => "nick-fl%C3%BCckiger")

      assert_empty sync.added + sync.conflicts + sync.invalid
    end
  end

  test "skips encoded values that aren't supported once decoded" do
    assert_unchanged do
      sync = apply("linkedin" => "a%2Fb", "speakerdeck" => "a%20%60b")

      assert_equal %w[linkedin speakerdeck], sync.invalid.map(&:field)
    end
  end

  test "keeps values with broken encoding as they are" do
    sync = apply("linkedin" => "speaker%zz", "speakerdeck" => "speaker%FF")

    assert_equal ["speaker%zz", "speaker%FF"], sync.added.map(&:value)
  end

  test "lists different values without changing them" do
    assert_unchanged do
      sync = apply("twitter" => "other")

      assert_empty sync.added
      assert_includes sync.report, "- Socials Speaker, twitter: `current` in `speakers.yml`, `other` on the profile"
    end
  end

  test "ignores blank values and values that only differ in how they're written" do
    speaker["mastodon"] = "https://ruby.social/@speaker"
    Static::Speaker.save!

    assert_unchanged do
      sync = apply("twitter" => "@Current", "mastodon" => "https://ruby.social/@Speaker/", "bluesky" => "")

      assert_empty sync.added + sync.conflicts + sync.invalid
    end
  end

  test "skips values that another speaker already uses" do
    Static::Speaker.create(name: "Other Speaker", github: "other-speaker", speakerdeck: "shared")

    assert_unchanged do
      sync = apply("speakerdeck" => "Shared")

      assert_empty sync.added
      assert_includes sync.report, "- Socials Speaker, speakerdeck: `Shared`, which is also used by Other Speaker"
    end
  end

  test "skips Speaker Deck handles on the ignore list" do
    assert_unchanged do
      sync = apply("speakerdeck" => "Plataformatec")

      assert_empty sync.added
      assert_includes sync.report, "- Socials Speaker, speakerdeck: `Plataformatec`, which is on the ignore list"
    end
  end

  test "skips values that several speakers have on their profile" do
    Static::Speaker.create(name: "Other Speaker", github: "other-speaker")

    assert_unchanged do
      sync = Static::Speaker::SocialsSync.new([
        {"github" => "socials-speaker", "speakerdeck" => "shared"},
        {"github" => "other-speaker", "speakerdeck" => "shared"}
      ]).apply!

      assert_empty sync.added
      assert_equal ["Socials Speaker", "Other Speaker"], sync.shared.map(&:speaker)
    end
  end

  test "skips unsupported values" do
    assert_unchanged do
      sync = apply("bluesky" => "https://example.com/me", "linkedin" => "a `b`", "mastodon" => "https://ruby.social/speaker")

      assert_equal %w[mastodon bluesky linkedin], sync.invalid.map(&:field)
      assert_not_includes sync.report, "a `b`"
    end
  end

  test "skips Bluesky handles without a domain and suggests the full handle" do
    assert_unchanged do
      sync = apply("bluesky" => "speaker")

      assert_equal %w[bluesky], sync.invalid.map(&:field)
      assert_includes sync.report, "- Socials Speaker, bluesky: `speaker` has no domain, it could be `speaker.bsky.social`"
    end
  end

  test "ignores websites" do
    speaker["website"] = ""
    Static::Speaker.save!

    assert_unchanged do
      sync = apply("website" => "https://example.com")

      assert_empty sync.added + sync.conflicts + sync.invalid
    end
  end

  test "ignores speakers that aren't in the file" do
    assert_unchanged do
      sync = Static::Speaker::SocialsSync.new([{"github" => "not-a-speaker-handle", "twitter" => "someone"}]).apply!

      assert_empty sync.added
    end
  end

  private

  def speaker
    Static::Speaker.find_by_github_handle("socials-speaker")
  end

  def apply(socials)
    Static::Speaker::SocialsSync.new([{"github" => "socials-speaker", **socials}]).apply!
  end

  def assert_unchanged(&block)
    assert_no_changes(-> { File.read(@sandboxed_speakers_file.path) }, &block)
  end
end
