require "test_helper"

class Static::Speaker::SocialsSyncTest < ActiveSupport::TestCase
  include StaticSpeakersSandbox

  setup do
    Static::Speaker.create(name: "Socials Speaker", github: "socials-speaker", twitter: "current", website: "http://www.example.com/")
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

  test "lists different values without changing them" do
    assert_unchanged do
      sync = apply("twitter" => "other")

      assert_empty sync.added
      assert_includes sync.report, "- Socials Speaker, twitter: `current` in `speakers.yml`, `other` on the profile"
    end
  end

  test "ignores blank values and values that only differ in how they're written" do
    assert_unchanged do
      sync = apply("twitter" => "@Current", "website" => "https://example.com", "bluesky" => "")

      assert_empty sync.added + sync.conflicts + sync.invalid
    end
  end

  test "skips unsupported values" do
    assert_unchanged do
      sync = apply("bluesky" => "https://example.com/me", "linkedin" => "a `b`", "mastodon" => "https://ruby.social/speaker")

      assert_equal %w[mastodon bluesky linkedin], sync.invalid.map(&:field)
      assert_not_includes sync.report, "a `b`"
    end
  end

  test "skips unsupported websites" do
    speaker["website"] = ""
    Static::Speaker.save!

    ["https://x.com/speaker", "https://speaker", "javascript:alert(1)", "https://exa mple.com"].each do |website|
      assert_equal ["website"], apply("website" => website).invalid.map(&:field), website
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
