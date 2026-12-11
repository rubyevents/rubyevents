# frozen_string_literal: true

require "test_helper"

class Talk::ChapterTest < ActiveSupport::TestCase
  setup do
    @talk = talks(:one)
    @talk.update_columns(video_provider: "youtube", duration_in_seconds: 1800)
  end

  test "parses YouTube style timestamps from a description" do
    description = <<~TEXT
      A talk about Ruby.

      0:00 Intro
      02:15 - Why Rails
      [10:05] Scaling one person
      - 1:02:03 | Q&A
    TEXT

    assert_equal [
      {start_seconds: 0, title: "Intro"},
      {start_seconds: 135, title: "Why Rails"},
      {start_seconds: 605, title: "Scaling one person"},
      {start_seconds: 3723, title: "Q&A"}
    ], Talk::Chapter::DescriptionParser.parse(description)
  end

  test "normalize sorts, deduplicates and drops chapters past the duration" do
    entries = [
      {start_seconds: 600, title: "Later"},
      {"start_seconds" => 0, "title" => "Intro"},
      {start_seconds: 0, title: "Duplicate intro"},
      {start_seconds: 300, title: "  Middle  "},
      {start_seconds: 2000, title: "After the end"}
    ]

    assert_equal [
      {start_seconds: 0, title: "Intro"},
      {start_seconds: 300, title: "Middle"},
      {start_seconds: 600, title: "Later"}
    ], Talk::Chapter.normalize(entries, duration: 1800)
  end

  test "normalize rejects lists that don't start at zero or have too few chapters" do
    assert_empty Talk::Chapter.normalize([{start_seconds: 10, title: "A"}, {start_seconds: 60, title: "B"}, {start_seconds: 120, title: "C"}])
    assert_empty Talk::Chapter.normalize([{start_seconds: 0, title: "A"}, {start_seconds: 60, title: "B"}])
  end

  test "normalize drops chapters shorter than the minimum length" do
    entries = [{start_seconds: 0, title: "A"}, {start_seconds: 5, title: "Too close"}, {start_seconds: 60, title: "B"}, {start_seconds: 120, title: "C"}]

    assert_equal %w[A B C], Talk::Chapter.normalize(entries).map { |chapter| chapter[:title] }
  end

  test "replace_for! replaces existing chapters" do
    Talk::Chapter.replace_for!(@talk, [{start_seconds: 0, title: "Old"}, {start_seconds: 60, title: "Old 2"}, {start_seconds: 120, title: "Old 3"}], source: :ai)
    Talk::Chapter.replace_for!(@talk, [{start_seconds: 0, title: "New"}, {start_seconds: 90, title: "New 2"}, {start_seconds: 180, title: "New 3"}], source: :description)

    assert_equal %w[New New\ 2 New\ 3], @talk.chapters.map(&:title)
    assert @talk.chapters.all?(&:description?)
  end

  test "generate_chapters uses timestamps from the description without calling the AI" do
    @talk.update_columns(description: "0:00 Intro\n5:00 Main part\n20:00 Q&A")

    @talk.agents.generate_chapters

    assert_equal ["Intro", "Main part", "Q&A"], @talk.chapters.reload.map(&:title)
    assert @talk.chapters.all?(&:description?)
  end
end
