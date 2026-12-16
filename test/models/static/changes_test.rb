require "test_helper"

class Yerba::Record::ChangesTest < ActiveSupport::TestCase
  Changes = Yerba::Record::Changes

  setup do
    @repository = Dir.mktmpdir("changes", Rails.root.join("tmp").to_s)
    @path = File.join(@repository, "tmp/data_changes.jsonl")
    @commits = 0
    git "init", "--quiet", "--initial-branch=main"
    git "config", "commit.gpgsign", "false"
  end

  teardown do
    Changes.path = nil
    Changes.reset!
    Yerba::Record::Blame.reset!
    FileUtils.remove_entry(@repository)
  end

  test "records added, updated and removed talks with their commit" do
    write_talks({id: "talk-a", title: "Talk A", video_provider: "scheduled"}, {id: "talk-b", title: "Talk B", video_provider: "scheduled"})
    commit "Add talks (#1)"
    write_talks({id: "talk-a", title: "Talk A", video_provider: "youtube"})
    commit "Publish Talk A (#2)"

    assert_equal [
      ["talk-a", "added", nil, nil, {"title" => "Talk A", "video_provider" => "scheduled", "event_id" => "demo-2026"}, 1],
      ["talk-b", "added", nil, nil, {"title" => "Talk B", "video_provider" => "scheduled", "event_id" => "demo-2026"}, 1],
      ["talk-b", "removed", nil, {"title" => "Talk B", "video_provider" => "scheduled", "event_id" => "demo-2026"}, nil, 2],
      ["talk-a", "updated", "video_provider", "scheduled", "youtube", 2]
    ], changes(Static::Talk)
  end

  test "ignores commits that only reformat or reorder" do
    write_talks({id: "talk-a", title: "Talk A"}, {id: "talk-b", title: "Talk B"})
    commit "Add talks"
    write "data/demo/demo-2026/videos.yml", <<~YAML
      # Talks
      - title: 'Talk B'
        id: talk-b

      - id: talk-a
        title: "Talk A"
    YAML
    commit "Reformat"

    assert_equal %w[added added], build.map(&:action)
  end

  test "follows a talk renamed through old_id and keeps its history" do
    write_talks({id: "talk-a", title: "Talk A"})
    commit "Add"
    write_talks({id: "talk-b", old_id: "talk-a", title: "Talk B"})
    commit "Rename"
    write_talks({id: "talk-b", title: "Talk B"})
    commit "Remove old_id"

    built = build

    assert_equal [["added", nil, {"title" => "Talk A", "event_id" => "demo-2026"}], ["renamed", "talk-a", "talk-b"], ["updated", "Talk A", "Talk B"]], built.history_of(Static::Talk, "talk-b").map { |change| [change.action, change.from, change.to] }
    assert_empty built.history_of(Static::Talk, "talk-a")
  end

  test "matches a talk that got an id or a new id by its title in the same file" do
    write_talks({title: "Talk A"}, {id: "talk-b", title: "Talk B"})
    commit "Add"
    write_talks({id: "talk-a", title: "Talk A"}, {id: "lightning-talk-b", title: "Talk B"})
    commit "Change ids"

    assert_equal [["Talk A", "talk-a"], ["talk-b", "lightning-talk-b"]], build.select(&:renamed?).map { |change| [change.from, change.to] }
  end

  test "doesn't guess between talks with the same title" do
    write_talks({id: "a", title: "Keynote"}, {id: "b", title: "Keynote"})
    commit "Add"
    write_talks({id: "c", title: "Keynote"}, {id: "d", title: "Keynote"})
    commit "Replace"

    assert_equal %w[added added removed removed added added], build.map(&:action)
  end

  test "nested talks have their own history and the parent only notes the change" do
    write_talks({id: "block", title: "Lightning Talks", talks: [{id: "child", title: "Child"}]})
    commit "Add"
    write_talks({id: "block", title: "Lightning Talks", talks: [{id: "child", title: "New title"}]})
    commit "Edit child"

    assert_equal [["block", "updated", "talks", nil, nil, nil], ["child", "updated", "title", "Child", "New title", nil]], changes(Static::Talk).last(2)
    assert_equal [{"title" => "Lightning Talks", "event_id" => "demo-2026"}, {"title" => "Child", "event_id" => "demo-2026"}], build.select(&:added?).map(&:to)
  end

  test "a talk moved to another event's file keeps its history" do
    write_talks({id: "talk-a", title: "Talk A"}, {id: "talk-b", title: "Talk B"})
    write_talks({id: "talk-c", title: "Talk C"}, event: "demo-2027")
    commit "Add"
    write_talks({id: "talk-b", title: "Talk B"})
    write_talks({id: "talk-c", title: "Talk C"}, {id: "talk-a", title: "Talk A"}, event: "demo-2027")
    commit "Move"

    assert_equal [["talk-a", "updated", "event_id", "demo-2026", "demo-2027", nil]], changes(Static::Talk).drop(3)
  end

  test "follows the records of a renamed event" do
    write "data/demo/demo-2026/event.yml", "---\nid: \"demo-2026\"\ntitle: \"Demo 2026\"\nlocation: \"Vienna\"\nkind: \"conference\"\n"
    write "data/demo/demo-2026/cfp.yml", "---\n- link: \"https://example.com\"\n  close_date: \"2026-05-01\"\n"
    write "data/demo/demo-2026/venue.yml", "---\nname: \"Hall\"\n"
    commit "Add"
    git "mv", "data/demo/demo-2026", "data/demo/demo-vienna"
    write "data/demo/demo-vienna/event.yml", "---\nid: \"demo-vienna\"\nold_ids:\n  - \"demo-2026\"\ntitle: \"Demo 2026\"\nlocation: \"Vienna\"\nkind: \"conference\"\n"
    commit "Rename"

    built = build

    assert_equal %w[added renamed], built.history_of(Static::Event, "demo-vienna").map(&:action)
    assert_equal %w[added renamed], built.history_of(Static::Venue, "demo-vienna").map(&:action)
    assert_equal %w[added renamed], built.history_of(Static::CFP, "demo-vienna/https://example.com").map(&:action)
  end

  test "tells an event's files from a series' files by the series.yml of that commit" do
    cfp = "---\n- link: \"https://example.com\"\n"
    write "data/demo/series.yml", "---\nid: \"demo\"\nname: \"Demo\"\n"
    write "data/demo/cfp.yml", cfp
    write "data/demo/demo-sub/series.yml", "---\nid: \"demo-sub\"\nname: \"Sub\"\n"
    write "data/demo/demo-sub/cfp.yml", cfp
    write "data/demo/demo-2026/cfp.yml", cfp
    commit "Add"

    built = build

    assert_equal ["demo-2026/https://example.com"], built.for_model(Static::CFP).map(&:key)
    assert_equal ["demo-sub/https://example.com", "demo/https://example.com"], built.for_model(Static::SeriesCFP).map(&:key).sort
  end

  test "an unchanged file that becomes a series' file is recorded for the series" do
    write "data/demo/series.yml", "---\nid: \"demo\"\nname: \"Demo\"\n"
    write "data/demo/demo-sub/cfp.yml", "---\n- link: \"https://example.com\"\n"
    commit "Add"
    write "data/demo/demo-sub/series.yml", "---\nid: \"demo-sub\"\nname: \"Sub\"\n"
    commit "Turn it into a series"

    built = build

    assert_equal %w[added removed], built.for_model(Static::CFP).map(&:action)
    assert_equal %w[added], built.history_of(Static::SeriesCFP, "demo-sub/https://example.com").map(&:action)
  end

  test "covers speakers, topics, schedules and sponsors" do
    write "data/speakers.yml", "---\n- name: \"Ann\"\n  slug: \"ann\"\n"
    write "data/topics.yml", "---\n- \"Testing\"\n"
    write "data/demo/demo-2026/schedule.yml", "---\ndays:\n  - name: \"Day 1\"\n    date: \"2026-09-10\"\n    grid: []\n"
    write "data/demo/demo-2026/sponsors.yml", "---\n- tiers:\n    - name: \"Gold\"\n      sponsors:\n        - name: \"Acme\"\n          slug: \"acme\"\n"
    commit "Add"
    write "data/speakers.yml", "---\n- name: \"Ann\"\n  slug: \"ann\"\n  github: \"ann\"\n"
    commit "Add handle"

    built = build

    assert_equal %w[added updated], built.history_of(Static::Speaker, "ann").map(&:action)
    assert_equal %w[Testing], built.for_model(Static::Topic).map(&:key)
    assert_equal %w[demo-2026], built.for_model(Static::Schedule).map(&:key)
    assert_equal %w[demo-2026/2026-09-10], built.for_model(Static::Schedule::Day).map(&:key)
    assert_equal %w[demo-2026/acme], built.for_model(Static::Sponsor::Entry).map(&:key)
  end

  test "a version that can't be parsed doesn't remove and add its records" do
    write_talks({id: "talk-a", title: "Talk A"})
    commit "Add"
    write "data/demo/demo-2026/videos.yml", "---\n- id: [\n"
    commit "Break"
    write_talks({id: "talk-a", title: "Fixed"})
    commit "Fix"

    assert_equal %w[added updated], build.map(&:action)
  end

  test "continues existing changes and matches a full build" do
    write "data/demo/series.yml", "---\nid: \"demo\"\nname: \"Demo\"\n"
    write_talks({id: "talk-a", title: "Talk A"})
    commit "Add"
    first = build.to_a
    write_talks({id: "talk-a", title: "New title"})
    write "data/demo/cfp.yml", "---\n- link: \"https://example.com\"\n"
    commit "Edit"
    continued = build.to_a
    read = Changes.read(@path).to_a
    File.delete(@path)

    assert_operator continued.size, :>, first.size
    assert_equal build.to_a, continued
    assert_equal continued, read
  end

  test "starts over when the commit of the existing changes isn't part of the history" do
    write_talks({id: "talk-a", title: "Talk A"})
    commit "Add"
    git "switch", "--quiet", "--create", "other"
    write_talks({id: "talk-a", title: "Other"})
    commit "Edit on a branch"
    build
    git "switch", "--quiet", "main"

    assert_equal %w[added], build.map(&:action)
  end

  test "records read their history from the changes and from blame for later commits" do
    write_talks({id: "talk-a", title: "Talk A", video_provider: "scheduled"})
    commit "Add (#1)"
    write_talks({id: "talk-a", title: "Talk A", video_provider: "youtube"})
    commit "Publish (#2)"
    build
    Changes.path = @path
    talk = demo_talk

    assert_equal 1, talk.first_commit.pr_number
    assert_equal 2, talk.commit.pr_number
    assert_equal 2, talk.commit_for(:video_provider).pr_number
    assert_equal 1, talk.commit_for(:title).pr_number
    assert_nil talk.commit_for(:description)
    assert_equal [%w[scheduled youtube]], talk.history(:video_provider).map { |change| [change.from, change.to] }

    write_talks({id: "talk-a", title: "New title", video_provider: "youtube"})
    commit "Retitle (#3)"
    File.utime(Time.now + 60, Time.now + 60, talks_path)
    talk = demo_talk

    assert_equal 1, talk.first_commit.pr_number
    assert_equal 3, talk.commit.pr_number
    assert_equal 3, talk.commit_for(:title).pr_number
    assert_equal 2, talk.commit_for(:video_provider).pr_number
  end

  test "records read their history without git" do
    write_talks({id: "talk-a", title: "Talk A"})
    commit "Add (#1)"
    build
    Changes.path = @path
    FileUtils.remove_entry(File.join(@repository, ".git"))

    assert_equal 1, demo_talk.commit.pr_number
    assert_equal Time.utc(2026, 1, 2), demo_talk.created_at
  end

  private

  def talks_path(event = "demo-2026")
    File.join(@repository, "data/demo/#{event}/videos.yml")
  end

  def demo_talk
    Static::Talk.in_file(talks_path).find_by(id: "talk-a")
  end

  def build
    Changes.build!(path: @path, root: @repository)
  end

  def changes(model)
    build.for_model(model).map { |change| [change.key, change.action, change.field, change.from, change.to, change.commit.pr_number] }
  end

  def write_talks(*talks, event: "demo-2026")
    write "data/demo/#{event}/videos.yml", Yerba::Document.from(talks.map(&:deep_stringify_keys)).to_s
  end

  def write(path, content)
    path = File.join(@repository, path)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, content)
  end

  def commit(subject)
    date = (Time.utc(2026, 1, 1) + (@commits += 1).days).iso8601
    git "add", "--all", "data"
    git "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "--quiet", "-m", subject, env: {"GIT_AUTHOR_DATE" => date, "GIT_COMMITTER_DATE" => date}
  end

  def git(*arguments, env: {})
    output, error, status = Open3.capture3(env, "git", *arguments, chdir: @repository)
    raise "git #{arguments.join(" ")} failed: #{error}" unless status.success?

    output
  end
end
