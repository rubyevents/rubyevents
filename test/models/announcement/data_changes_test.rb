require "test_helper"

class Announcement::DataChangesTest < ActiveSupport::TestCase
  setup do
    @repository = Dir.mktmpdir("data_changes", Rails.root.join("tmp").to_s)
    git "init", "--quiet", "--initial-branch=main"

    write "data/demo/demo-2026/event.yml", <<~YAML
      ---
      id: "demo-2026"
      title: "Demo 2026"
      start_date: "2026-10-10"
      end_date: "2026-10-11"
      location: "Vienna, Austria"
    YAML
    write "data/demo/demo-2026/videos.yml", <<~YAML
      ---
      - id: "talk-a"
        title: "Talk A"
        video_provider: "scheduled"
    YAML
    commit "Add Demo 2026 (#1)", date: "2026-08-15T12:00:00Z"

    write "data/demo/demo-2026/videos.yml", <<~YAML
      ---
      - id: "talk-a"
        title: "Talk A"
        video_provider: "youtube"
      - id: "talk-b"
        title: "Talk B"
        video_provider: "youtube"
      - id: "talk-c"
        title: "Talk C"
        video_provider: "scheduled"
      - id: "talk-d"
        title: "Talk D"
        video_provider: "not_recorded"
    YAML
    write "data/demo/demo-2026/schedule.yml", "---\ndays: []\n"
    commit "Add Demo 2026 videos (#42)", date: "2026-09-20T12:00:00Z"

    write "data/demo/demo-2027/event.yml", <<~YAML
      ---
      id: "demo-2027"
      title: "Demo 2027"
      start_date: "2027-05-03"
      end_date: "2027-05-03"
      location: "Vienna, Austria"
    YAML
    commit "Add Demo 2027", date: "2026-09-25T12:00:00Z"

    @direct_push_sha = git("rev-parse", "HEAD").strip
    @data_changes = data_changes
  end

  teardown do
    FileUtils.remove_entry(@repository)
  end

  test "credits published videos to the PR from the squash commit subject" do
    assert_equal "📺 2 videos published for [Demo 2026](/events/demo-2026/talks) in PR [42](https://github.com/rubyevents/rubyevents/pull/42)", @data_changes.videos_markdown
  end

  test "includes uploaded videos in new data" do
    assert_includes @data_changes.new_data_markdown, "### Uploaded videos\n\n📺 2 videos published for [Demo 2026](/events/demo-2026/talks) in PR [42]"
  end

  test "lists new data and credits direct pushes to the commit" do
    markdown = @data_changes.new_data_markdown

    assert_includes markdown, "📆 [Demo 2027](/events/demo-2027)(May 03, 2027 in Vienna, Austria) added in commit [#{@direct_push_sha[0, 9]}](https://github.com/rubyevents/rubyevents/commit/#{@direct_push_sha})"
    assert_includes markdown, "🎤 2 talks added to [Demo 2026](/events/demo-2026/talks) in PR [42]"
    assert_includes markdown, "🗓️ The schedule for [Demo 2026](/events/demo-2026/schedule) has been released!"
    assert_not_includes markdown, "[Demo 2026](/events/demo-2026) added"
  end

  test "orders entries by file path" do
    write "data/alpha/alpha-2026/event.yml", <<~YAML
      ---
      id: "alpha-2026"
      title: "Alpha 2026"
      start_date: "2026-09-30"
      end_date: "2026-09-30"
      location: "Vienna, Austria"
    YAML
    write "data/zulu/zulu-2026/event.yml", <<~YAML
      ---
      id: "zulu-2026"
      title: "Zulu 2026"
      start_date: "2026-09-05"
      end_date: "2026-09-05"
      location: "Vienna, Austria"
    YAML
    commit "Add Alpha and Zulu (#47)", date: "2026-09-29T12:00:00Z"

    markdown = data_changes.new_data_markdown
    new_events = markdown[/### New events\n\n(.*?)\n\n###/m, 1]

    assert_equal ["/events/alpha-2026", "/events/demo-2027", "/events/zulu-2026"], new_events.lines.filter_map { |line| line[%r{\(/events/[^)]+\)}, 0]&.delete("()") }
  end

  test "doesn't list a schedule for an event that has already passed" do
    write "data/past/past-2026/event.yml", <<~YAML
      ---
      id: "past-2026"
      title: "Past 2026"
      start_date: "2026-08-10"
      end_date: "2026-08-11"
      location: "Vienna, Austria"
    YAML
    write "data/past/past-2026/schedule.yml", "---\ndays: []\n"
    commit "Add Past 2026 schedule (#49)", date: "2026-09-29T12:00:00Z"

    markdown = data_changes.new_data_markdown

    assert_includes markdown, "🗓️ The schedule for [Demo 2026](/events/demo-2026/schedule) has been released!"
    assert_not_includes markdown, "/events/past-2026/schedule"
  end

  test "doesn't list talks added to an event that has already passed" do
    write "data/past/past-2026/event.yml", <<~YAML
      ---
      id: "past-2026"
      title: "Past 2026"
      start_date: "2026-08-10"
      end_date: "2026-08-11"
      location: "Vienna, Austria"
    YAML
    write "data/past/past-2026/videos.yml", <<~YAML
      ---
      - id: "talk-past"
        title: "Past Talk"
        video_provider: "scheduled"
      - id: "talk-past-video"
        title: "Past Video"
        video_provider: "youtube"
    YAML
    commit "Add Past 2026 talk and video (#50)", date: "2026-09-29T12:00:00Z"

    changes = data_changes

    new_talks = changes.new_data_markdown[/### New talks\n\n(.*?)(?=\n\n### )/m, 1]

    assert_not_includes new_talks, "/events/past-2026/talks"
    assert_includes new_talks, "1 talk added to 1 past event including Past 2026"
    assert_includes new_talks, "🎤 2 talks added to [Demo 2026](/events/demo-2026/talks) in PR [42]"
    assert_includes changes.new_data_markdown, "📺 1 video published for [Past 2026](/events/past-2026/talks) in PR [50]"
  end

  test "treats an event ending on the last day of the newsletter month as past" do
    write "data/boundary/boundary-2026/event.yml", <<~YAML
      ---
      id: "boundary-2026"
      title: "Boundary 2026"
      start_date: "2026-09-29"
      end_date: "2026-09-30"
      location: "Vienna, Austria"
    YAML
    write "data/boundary/boundary-2026/schedule.yml", "---\ndays: []\n"
    write "data/boundary/boundary-2026/videos.yml", <<~YAML
      ---
      - id: "talk-boundary"
        title: "Boundary Talk"
        video_provider: "scheduled"
    YAML
    commit "Add Boundary 2026 details (#51)", date: "2026-09-29T12:00:00Z"

    markdown = data_changes.new_data_markdown

    assert_not_includes markdown, "/events/boundary-2026/schedule"
    assert_not_includes markdown, "/events/boundary-2026/talks"
  end

  test "summarizes past talks by series and keeps future talks enumerated" do
    {
      "past/past-2026-a" => 2,
      "past/past-2026-b" => 3,
      "alpha/alpha-2026" => 1,
      "other/other-2026" => 1,
      "zulu/zulu-2026" => 1
    }.each do |directory, talk_count|
      id = File.basename(directory)
      write "data/#{directory}/event.yml", <<~YAML
        ---
        id: "#{id}"
        title: "#{id.sub(/-\d{4}\z/, "").humanize} 2026"
        start_date: "2026-08-10"
        end_date: "2026-08-11"
        location: "Vienna, Austria"
      YAML
      talks = talk_count.times.map { |index| "- id: \"talk-#{id}-#{index}\"\n  title: \"Talk #{index}\"\n  video_provider: \"scheduled\"" }
      write "data/#{directory}/videos.yml", (["---"] + talks).join("\n") + "\n"
    end
    commit "Add past talks (#52)", date: "2026-09-29T12:00:00Z"

    new_talks = data_changes.new_data_markdown[/### New talks\n\n(.*?)(?=\n\n### )/m, 1]

    assert_includes new_talks, "🎤 2 talks added to [Demo 2026](/events/demo-2026/talks) in PR [42]"
    assert_includes new_talks, "8 talks added to 5 past events including Past, Alpha 2026, and Other 2026"
    assert_not_includes new_talks, "Zulu"
  end

  test "uses the series name from the series-level file" do
    write "data/parent/child/series.yml", <<~YAML
      ---
      id: "child"
      name: "Child Ruby"
    YAML
    write "data/parent/child/child-2026/event.yml", <<~YAML
      ---
      id: "child-2026"
      title: "Child 2026"
      start_date: "2026-08-10"
      end_date: "2026-08-11"
      location: "Vienna, Austria"
    YAML
    write "data/parent/child/child-2026/videos.yml", <<~YAML
      ---
      - id: "talk-child"
        title: "Child Talk"
        video_provider: "scheduled"
    YAML
    write "data/parent/child/child-2027/event.yml", <<~YAML
      ---
      id: "child-2027"
      title: "Child 2027"
      start_date: "2026-08-12"
      end_date: "2026-08-13"
      location: "Vienna, Austria"
    YAML
    write "data/parent/child/child-2027/videos.yml", <<~YAML
      ---
      - id: "talk-child-two"
        title: "Another Child Talk"
        video_provider: "scheduled"
    YAML
    commit "Add nested series and talks (#53)", date: "2026-09-29T12:00:00Z"

    assert_includes data_changes.new_data_markdown, "2 talks added to 2 past events including Child Ruby"
  end

  test "doesn't count a talk moved to another event's file as added" do
    write "data/demo/demo-2026/videos.yml", <<~YAML
      ---
      - id: "talk-a"
        title: "Talk A"
        video_provider: "youtube"
      - id: "talk-b"
        title: "Talk B"
        video_provider: "youtube"
      - id: "talk-d"
        title: "Talk D"
        video_provider: "not_recorded"
    YAML
    write "data/demo/demo-2027/videos.yml", <<~YAML
      ---
      - id: "talk-c"
        title: "Talk C"
        video_provider: "scheduled"
    YAML
    commit "Move Talk C to Demo 2027 (#43)", date: "2026-09-28T12:00:00Z"

    markdown = data_changes.new_data_markdown

    assert_includes markdown, "🎤 2 talks added to [Demo 2026](/events/demo-2026/talks) in PR [42]"
    assert_not_includes markdown, "[Demo 2027](/events/demo-2027/talks)"
  end

  test "doesn't list sponsors or involvements while those sections are disabled" do
    write "data/demo/demo-2026/sponsors.yml", <<~YAML
      ---
      - tiers:
          - name: "Gold"
            level: 1
            sponsors:
              - name: "Acme"
                slug: "acme"
    YAML
    write "data/demo/demo-2026/involvements.yml", <<~YAML
      ---
      - name: "Organizer"
        users:
          - "Jane Doe"
    YAML
    commit "Add Demo 2026 sponsors and organizers (#45)", date: "2026-09-26T12:00:00Z"

    write "data/demo/demo-2026/sponsors.yml", <<~YAML
      ---
      - tiers:
          - name: "Gold"
            level: 1
            sponsors:
              - name: "Acme"
                slug: "acme-inc"
              - name: "Globex"
                slug: "globex"
    YAML
    write "data/demo/demo-2026/involvements.yml", <<~YAML
      ---
      - name: "Organizer"
        users:
          - "Jane Doe"
          - "John Doe"
    YAML
    commit "Update Demo 2026 sponsors and organizers (#46)", date: "2026-09-27T12:00:00Z"

    markdown = data_changes.new_data_markdown

    assert_not_includes markdown, "/events/demo-2026/sponsors"
    assert_not_includes markdown, "involvement added"
  end

  test "doesn't count an event moved to another directory as new" do
    FileUtils.mkdir_p(File.join(@repository, "data/demo-conf"))
    FileUtils.mv(File.join(@repository, "data/demo/demo-2026"), File.join(@repository, "data/demo-conf/demo-2026"))
    write "data/demo-conf/demo-2026/event.yml", <<~YAML
      ---
      id: "demo-2026"
      title: "Demo Conf 2026"
      description: |-
        The 2026 edition of Demo Conf, moved into its own series.
      kind: "conference"
      timezone: "Europe/Vienna"
      start_date: "2026-09-10T09:00:00"
      end_date: "2026-09-11T18:00:00"
      location: "Wien, Österreich"
      website: "https://demo-conf.example.com"
      tickets_url: "https://demo-conf.example.com/tickets"
      banner_background: "#000000"
      featured_background: "#111111"
      featured_color: "#FFFFFF"
      coordinates:
        latitude: 48.2082
        longitude: 16.3738
    YAML
    commit "Move Demo 2026 into the Demo Conf series (#44)", date: "2026-09-28T12:00:00Z"

    changes = data_changes

    assert_equal "📺 2 videos published for [Demo 2026](/events/demo-2026/talks) in PR [42](https://github.com/rubyevents/rubyevents/pull/42)", changes.videos_markdown
    assert_not_includes changes.new_data_markdown, "/pull/44"
  end

  private

  def data_changes
    Announcement::DataChanges.new(month: Date.new(2026, 9, 1), ref: "main", repository_path: @repository)
  end

  def write(path, content)
    full_path = File.join(@repository, path)
    FileUtils.mkdir_p(File.dirname(full_path))
    File.write(full_path, content)
  end

  def commit(subject, date:)
    git "add", "--all"
    git "-c", "user.name=Test", "-c", "user.email=test@example.com", "commit", "--quiet", "-m", subject, env: {"GIT_AUTHOR_DATE" => date, "GIT_COMMITTER_DATE" => date}
  end

  def git(*arguments, env: {})
    output, error, status = Open3.capture3(env, "git", *arguments, chdir: @repository)
    raise "git #{arguments.join(" ")} failed: #{error}" unless status.success?

    output
  end
end
