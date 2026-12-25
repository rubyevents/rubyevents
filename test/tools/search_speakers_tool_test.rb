require "test_helper"

class SearchSpeakersToolTest < ActiveSupport::TestCase
  include StaticSpeakersSandbox

  setup do
    File.write(@sandboxed_speakers_file.path, <<~YAML)
      ---
      - name: "Matz"
        github: "matz"
        twitter: "yukihiro_matz"
        slug: "matz"
        aliases:
          - name: "Yukihiro Matsumoto"
            slug: "yukihiro-matsumoto"
      - name: "Aaron Patterson"
        github: "tenderlove"
        twitter: "tendloving"
        mastodon: "https://mastodon.social/@tenderlove"
        slug: "aaron-patterson"
      - name: "DHH"
        github: "dhh"
        linkedin: "dhh"
        slug: "dhh"
    YAML
    Static::Speaker.unload!
  end

  test "finds speaker by name" do
    result = build_tool.execute(query: "Matz")

    assert_equal 1, result[:speakers].size
    assert_equal "Matz", result[:speakers].first[:name]
  end

  test "finds speaker by github handle" do
    result = build_tool.execute(query: "tenderlove")

    assert_equal 1, result[:speakers].size
    assert_equal "Aaron Patterson", result[:speakers].first[:name]
  end

  test "finds speaker by alias name" do
    result = build_tool.execute(query: "Yukihiro Matsumoto")

    assert_equal 1, result[:speakers].size
    assert_equal "Matz", result[:speakers].first[:name]
    assert_includes result[:speakers].first[:aliases].pluck("name"), "Yukihiro Matsumoto"
  end

  test "finds speaker by slug" do
    result = build_tool.execute(query: "aaron-patterson")

    assert_equal 1, result[:speakers].size
    assert_equal "Aaron Patterson", result[:speakers].first[:name]
  end

  test "case insensitive search" do
    result = build_tool.execute(query: "matz")

    assert_equal 1, result[:speakers].size
    assert_equal "Matz", result[:speakers].first[:name]
  end

  test "returns empty array when no matches" do
    result = build_tool.execute(query: "nonexistent")

    assert_equal [], result[:speakers]
  end

  test "returns multiple matches for partial query" do
    result = build_tool.execute(query: "a")

    assert result[:speakers].size > 1
  end

  private

  def build_tool
    RecordTools.all.fetch("search_speakers").new
  end
end
