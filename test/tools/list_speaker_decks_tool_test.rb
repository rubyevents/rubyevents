require "test_helper"

class ListSpeakerDecksToolTest < ActiveSupport::TestCase
  include StaticSpeakersSandbox

  FEED = <<~XML
    <?xml version="1.0" encoding="UTF-8"?>
    <rss version="2.0">
      <channel>
        <title>Matz</title>
        <link>https://speakerdeck.com/matz-decks</link>
        <description>Decks</description>
        <item>
          <title>Ruby 4</title>
          <link>https://speakerdeck.com/matz-decks/ruby-4</link>
          <description> About Ruby 4 </description>
          <pubDate>Thu, 25 Dec 2025 00:00:00 +0000</pubDate>
        </item>
      </channel>
    </rss>
  XML

  setup do
    File.write(@sandboxed_speakers_file.path, <<~YAML)
      ---
      - name: "Matz"
        github: "matz"
        speakerdeck: "matz-decks"
        slug: "matz"
      - name: "DHH"
        github: "dhh"
        slug: "dhh"
    YAML
    Static::Speaker.unload!
  end

  test "returns the decks of a speaker without using the database" do
    VCR.turned_off do
      stub_request(:get, "https://speakerdeck.com/matz-decks.rss").to_return(body: FEED)

      result = assert_no_queries { ListSpeakerDecksTool.new.execute(speaker: "matz") }

      assert_equal "Matz", result[:speaker_name]
      assert_equal "matz", result[:speaker_slug]
      assert_equal "matz-decks", result[:username]
      assert_equal "https://speakerdeck.com/matz-decks", result[:profile_url]
      assert_equal 1, result[:deck_count]
      assert_equal ["Ruby 4", "https://speakerdeck.com/matz-decks/ruby-4", "About Ruby 4"], result[:decks].first.values_at(:title, :url, :description)
      assert_equal Time.utc(2025, 12, 25), Time.parse(result[:decks].first[:published_at])
    end
  end

  test "returns an error when the speaker has no SpeakerDeck username" do
    assert_equal({error: "Speaker 'DHH' has no SpeakerDeck username in data/speakers.yml"}, ListSpeakerDecksTool.new.execute(speaker: "DHH"))
  end

  test "returns an error when the speaker is not found" do
    assert_equal({error: "Speaker 'Nobody' not found. Use search_speakers to find them."}, ListSpeakerDecksTool.new.execute(speaker: "Nobody"))
  end
end
