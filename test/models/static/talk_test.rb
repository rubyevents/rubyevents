# frozen_string_literal: true

require "test_helper"

class Static::TalkTest < ActiveSupport::TestCase
  test "kind uses the explicit kind from the YAML when set" do
    video = Static::Talk.new("title" => "Keynote: Something", "kind" => "panel")

    assert_equal "panel", video.kind
  end

  test "kind is inferred from the title when not set in the YAML" do
    video = Static::Talk.new("title" => "Keynote: Something")

    assert_equal "keynote", video.kind
  end

  test "kind defaults to talk when the title does not classify" do
    video = Static::Talk.new("title" => "Building Better APIs")

    assert_equal "talk", video.kind
  end

  test "languages wraps a single language" do
    video = Static::Talk.new("title" => "A", "language" => "Japanese")

    assert_equal "Japanese", video.language
    assert_equal ["Japanese"], video.languages
    assert video.language_set?
  end

  test "language is the first of several languages" do
    video = Static::Talk.new("title" => "A", "languages" => ["English", "Japanese"])

    assert_equal "English", video.language
    assert_equal ["English", "Japanese"], video.languages
    assert video.language_set?
  end

  test "a talk without a language has no languages" do
    video = Static::Talk.new("title" => "A")

    assert_nil video.language
    assert_empty video.languages
    assert_not video.language_set?
  end

  test "kind reads an explicit kind from a real videos.yml entry" do
    video = Static::Talk.find_by_static_id("drew-bragg-gameshow-brightonruby-2024")

    assert_equal "gameshow", video.kind
  end

  test "find_or_initialize_talk finds the talk by id" do
    talk = talks(:one)
    video = Static::Talk.new("id" => talk.static_id)

    assert_equal talk, video.find_or_initialize_talk
  end

  test "find_or_initialize_talk falls back to old_id and re-slugs the talk" do
    talk = talks(:one)
    video = Static::Talk.new("id" => "new-id-for-talk", "old_id" => talk.static_id)

    found = video.find_or_initialize_talk

    assert_equal talk, found
    assert_equal "new-id-for-talk", found.static_id
  end

  test "find_or_initialize_talk prefers the new id over old_id" do
    talk = talks(:one)
    other = talks(:two)
    video = Static::Talk.new("id" => talk.static_id, "old_id" => other.static_id)

    assert_equal talk, video.find_or_initialize_talk
  end

  test "find_or_initialize_talk initializes a new talk when neither id matches" do
    video = Static::Talk.new("id" => "brand-new-talk-id", "old_id" => "gone-id")

    found = video.find_or_initialize_talk

    assert found.new_record?
    assert_equal "brand-new-talk-id", found.static_id
  end

  test "importing videos.yml merges a leftover talk under the old id and keeps its history" do
    event = Event.create!(name: "RubyConf Austria 2026", slug: "rubyconf-austria-2026", series: EventSeries.create!(name: "RubyConf Austria", slug: "rubyconf-austria"))
    current = create_talk("lightning-talks-rubyconf-austria-2026", event: event)
    old = create_talk("lightning-talk-rubyconf-austria-2026", event: event)
    old_slug = old.slug
    watched = WatchedTalk.create!(user: users(:one), talk: old, watched: true, progress_seconds: 10)
    saved = WatchListTalk.create!(watch_list: WatchList.create!(user: users(:one), name: "Later"), talk: old)

    capture_io { Static::DataImporter.import("data/rubyconf-austria/rubyconf-austria-2026/videos.yml") }

    assert_not Talk.exists?(old.id)
    assert_equal current, watched.reload.talk
    assert_equal current, saved.reload.talk
    assert_equal current, Talk.find_by_slug_or_alias(old_slug)
  end

  test "merge_old_talk! keeps the watched entry when a user has the talk under both ids" do
    current = create_talk("new-id")
    old = create_talk("old-id")
    WatchedTalk.create!(user: users(:one), talk: current, watched: false, progress_seconds: 5)
    watched = WatchedTalk.create!(user: users(:one), talk: old, watched: true, progress_seconds: 100)
    kept = WatchedTalk.create!(user: users(:two), talk: current, watched: true, progress_seconds: 100)
    WatchedTalk.create!(user: users(:two), talk: old, watched: false, progress_seconds: 5)

    Static::Talk.new("id" => "new-id", "old_id" => "old-id").merge_old_talk!(current)

    assert_equal [watched, kept].map(&:id).sort, current.watched_talks.reload.pluck(:id).sort
    assert_not Talk.exists?(old.id)
  end

  test "merge_old_talk! leaves a talk alone when its id is used by another talk in the data" do
    current = create_talk("new-id")
    reused = create_talk("marco-roth-rubyconf-austria-2026")

    Static::Talk.new("id" => "new-id", "old_id" => reused.static_id).merge_old_talk!(current)

    assert Talk.exists?(reused.id)
  end

  test "import! imports the remaining talks and then raises when one fails to save" do
    invalid = ActiveRecord::RecordInvalid.new(::Talk.new)
    imported = []
    talks = %w[first broken last].map do |id|
      talk = Struct.new(:id, :title, :parent).new(id, id.capitalize)
      talk.define_singleton_method(:import!) { |**| (id == "broken") ? raise(invalid) : (imported << id) && id }
      talk
    end

    Static::Talk.stub(:all, talks) do
      error = assert_raises(Static::ImportError) { Static::Talk.import! }

      assert_match "broken", error.message
    end

    assert_equal %w[first last], imported
  end

  private

  def create_talk(static_id, event: events(:future_conference))
    Talk.create!(title: static_id.titleize, static_id: static_id, event: event, date: "2026-05-29", video_provider: "not_recorded", video_id: static_id)
  end
end
