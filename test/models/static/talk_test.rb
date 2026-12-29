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

  test "is invalid when the title infers a non-default kind that isn't set" do
    talk = Static::Talk.new("title" => "Keynote: The Future", "video_provider" => "not_recorded")

    assert_not talk.valid?
    assert_match(/\Akind is inferred as "keynote" from the title/, talk.errors.full_messages.first)
  end

  test "is valid with an explicit kind, even one that disagrees with the title" do
    assert Static::Talk.new("title" => "Keynote: The Future", "kind" => "keynote", "speakers" => ["Jane Doe"]).valid?
    assert Static::Talk.new("title" => "Keynote: The Future", "kind" => "talk", "speakers" => ["Jane Doe"]).valid?
    assert Static::Talk.new("title" => "I love Ruby", "speakers" => ["Jane Doe"]).valid?
  end

  test "is invalid with a redundant kind: talk, unless the talk is short" do
    talk = Static::Talk.new("title" => "I love Ruby", "kind" => "talk", "speakers" => ["Jane Doe"])

    assert_not talk.valid?
    assert_match(/redundant/, talk.errors.full_messages.first)
    assert Static::Talk.new("title" => "I love Ruby", "kind" => "talk", "start_cue" => "00:00", "end_cue" => "05:00", "speakers" => ["Jane Doe"]).valid?
  end

  test "checks the kind of nested talks" do
    videos = [{"id" => "lightning-talks", "title" => "Lightning Talks", "kind" => "lightning_talk", "video_provider" => "children", "talks" => [{"id" => "foo", "title" => "Lightning Talk: Foo"}]}]

    with_temp_videos(videos) do |talks|
      nested = talks.find_by(id: "foo")

      assert_not nested.valid?
      assert_match(/inferred as "lightning_talk"/, nested.errors.full_messages.first)
    end
  end

  test "id and old_id must be unique across all talks when linting" do
    talk = Static::Talk.new("id" => "new-talk", "old_id" => "drew-bragg-brightonruby-2024", "title" => "A talk", "speakers" => ["Jane Doe"])

    assert talk.valid?
    assert_not talk.valid?(:lint)
    assert_match(%r{\Aold_id "drew-bragg-brightonruby-2024" is not unique, it is also used at data/brightonruby/}, talk.errors.full_messages_for(:old_id).first)
  end

  test "a nested talk with a speaker and start_cue needs an extracted thumbnail when linting" do
    videos = [{"id" => "parent", "title" => "Meta", "kind" => "lightning_talk", "video_id" => "PARENT", "talks" => [{"id" => "jane-doe", "title" => "Lightning Talk: Hi", "kind" => "lightning_talk", "video_id" => "jane-doe", "start_cue" => "01:00", "speakers" => ["Jane Doe"]}]}]

    with_temp_videos(videos) do |talks, root|
      talk = talks.find_by(id: "jane-doe")

      talk.valid?(:lint)
      assert_includes talk.errors.full_messages, %(missing thumbnail for talk "jane-doe" at app/assets/images/thumbnails/testconf-2024/parent/jane-doe.webp. Run `bin/rails extract_thumbnails` to generate it.)

      thumbnail = File.join(root, "app/assets/images/thumbnails/testconf-2024/parent/jane-doe.webp")
      FileUtils.mkdir_p(File.dirname(thumbnail))
      FileUtils.touch(thumbnail)

      talk = talks.find_by(id: "jane-doe")
      talk.valid?(:lint)

      assert_empty talk.errors.full_messages.grep(/missing thumbnail/)
    end
  end

  test "a top-level talk cut from a shared recording needs an extracted thumbnail named after its id when linting" do
    videos = [{"id" => "jane-doe-testconf-2024", "title" => "Hi", "video_provider" => "youtube", "video_id" => "abcdefghijk", "start_cue" => "01:00", "end_cue" => "20:00", "speakers" => ["Jane Doe"]}]

    with_temp_videos(videos) do |talks, root|
      talk = talks.find_by(id: "jane-doe-testconf-2024")

      talk.valid?(:lint)
      assert_includes talk.errors.full_messages, %(missing thumbnail for talk "jane-doe-testconf-2024" at app/assets/images/thumbnails/testconf-2024/jane-doe-testconf-2024.webp. Run `bin/rails extract_thumbnails` to generate it.)

      thumbnail = File.join(root, "app/assets/images/thumbnails/testconf-2024/jane-doe-testconf-2024.webp")
      FileUtils.mkdir_p(File.dirname(thumbnail))
      FileUtils.touch(thumbnail)

      talk = talks.find_by(id: "jane-doe-testconf-2024")
      talk.valid?(:lint)

      assert_empty talk.errors.full_messages.grep(/missing thumbnail/)
    end
  end

  test "a top-level talk without a start_cue doesn't need an extracted thumbnail" do
    videos = [{"id" => "jane-doe-testconf-2024", "title" => "Hi", "video_provider" => "youtube", "video_id" => "abcdefghijk", "speakers" => ["Jane Doe"]}]

    with_temp_videos(videos) do |talks|
      talk = talks.find_by(id: "jane-doe-testconf-2024")
      talk.valid?(:lint)

      assert_empty talk.errors.full_messages.grep(/missing thumbnail/)
    end
  end

  test "talks without speakers or a start_cue don't need an extracted thumbnail" do
    videos = [{"id" => "parent", "title" => "Meta", "kind" => "lightning_talk", "talks" => [
      {"id" => "open-mic", "title" => "Lightning Talk: Open Mic", "kind" => "lightning_talk", "video_id" => "open-mic", "start_cue" => "01:00", "speakers" => []},
      {"id" => "todo", "title" => "Lightning Talk: Todo", "kind" => "lightning_talk", "video_id" => "todo", "start_cue" => "TODO", "speakers" => ["Jane Doe"]}
    ]}]

    with_temp_videos(videos) do |talks|
      %w[open-mic todo].each do |id|
        talk = talks.find_by(id: id)
        talk.valid?(:lint)

        assert_empty talk.errors.full_messages.grep(/missing thumbnail/)
      end
    end
  end

  ["not_recorded", "scheduled", "not_published", "children", "parent"].each do |provider|
    test "published_at must not be set when video_provider is #{provider}" do
      talk = Static::Talk.new("title" => "A talk", "speakers" => ["Jane Doe"], "video_provider" => provider, "published_at" => "2024-01-15")

      assert_not talk.valid?
      assert_equal [%(published_at (2024-01-15) must not be set when video_provider is "#{provider}")], talk.errors.full_messages
    end

    test "published_at can be absent when video_provider is #{provider}" do
      assert Static::Talk.new("title" => "A talk", "speakers" => ["Jane Doe"], "video_provider" => provider).valid?
    end
  end

  test "published_at is allowed for a watchable provider" do
    assert Static::Talk.new("title" => "A talk", "speakers" => ["Jane Doe"], "video_provider" => "youtube", "published_at" => "2024-01-15T09:00:00Z").valid?
  end

  test "checks the published_at of nested talks" do
    videos = [{"id" => "container", "title" => "Container", "video_provider" => "children", "talks" => [{"id" => "nested", "title" => "Nested", "speakers" => ["Jane Doe"], "video_provider" => "not_recorded", "video_id" => "nested", "published_at" => "2024-01-15"}]}]

    with_temp_videos(videos) do |talks|
      nested = talks.find_by(id: "nested")

      assert_not nested.valid?
      assert_equal [%(published_at (2024-01-15) must not be set when video_provider is "not_recorded")], nested.errors.full_messages
    end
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

  def with_temp_videos(videos)
    root = Dir.mktmpdir
    path = File.join(root, "data", "testconf", "testconf-2024", "videos.yml")
    FileUtils.mkdir_p(File.dirname(path))
    Yerba::Document.from(videos).save_to!(path)

    yield Static::Talk.in_file(path), root
  ensure
    FileUtils.rm_rf(root)
  end

  def create_talk(static_id, event: events(:future_conference))
    Talk.create!(title: static_id.titleize, static_id: static_id, event: event, date: "2026-05-29", video_provider: "not_recorded", video_id: static_id)
  end
end
