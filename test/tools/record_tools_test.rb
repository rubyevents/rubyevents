require "test_helper"

class RecordToolsTest < ActiveSupport::TestCase
  include StaticDataSandbox
  include StaticSpeakersSandbox

  test "builds the tools a model declares" do
    assert_equal %w[search_talks list_event_talks list_speaker_talks get_talk update_talk], tools.keys
    assert_equal tools.keys, tools.values.map { |tool| tool.new.name }
  end

  test "takes descriptions, types, allowed values and patterns from the model's schema" do
    properties = tools["update_talk"].new.parameters_schema["properties"]

    assert_equal VideoSchema.properties[:slides_url][:description], properties["slides_url"]["description"]
    assert_equal "array", properties["speakers"]["type"]
    assert_equal VideoSchema.properties[:kind][:enum], properties["kind"]["enum"]
    assert_equal VideoSchema.properties[:date][:pattern], properties["date"]["pattern"]
    assert_equal ["id"], tools["update_talk"].new.parameters_schema["required"]
  end

  test "leaves out fields that are not declared and long lists of allowed values" do
    properties = tools["update_talk"].new.parameters_schema["properties"]

    refute_includes properties.keys, "old_id"
    refute properties["language"].key?("enum")
  end

  test "only the update tool writes" do
    assert_equal %w[update_event update_event_series update_talk], RecordTools.all.reject { |_, tool| tool.annotations[:read_only_hint] }.keys
  end

  test "searches the declared fields" do
    with_talks do
      assert_equal ["The First Talk"], call("search_talks", query: "first")[:talks].pluck(:title)
      assert_equal ["The Keynote"], call("search_talks", query: "matz")[:talks].pluck(:title)
      assert_equal 4, call("search_talks")[:total_count]
    end
  end

  test "shows speakers by name and leaves out empty fields" do
    with_talks do
      expected = {
        id: "first-speaker-testconf-2025",
        title: "The First Talk",
        kind: "talk",
        speakers: ["First Speaker"],
        date: "2025-05-01",
        event_id: "testconf-2025",
        video_provider: "scheduled",
        video_id: "first-speaker-testconf-2025"
      }

      assert_equal expected, call("search_talks", query: "first")[:talks].first
    end
  end

  test "filters by the declared fields" do
    with_talks do
      assert_equal ["The Keynote"], call("search_talks", kind: "keynote")[:talks].pluck(:title)
    end
  end

  test "lists the talks of an event, by slug and by title" do
    with_talks do
      result = call("list_event_talks", event: "testconf-2025", limit: 2)

      assert_equal "testconf-2025", result[:event]
      assert_equal "data/testconf/testconf-2025/event.yml", result[:file]
      assert_equal 4, result[:total_count]
      assert_equal ["The First Talk", "The Keynote"], result[:talks].pluck(:title)
      assert_equal result, call("list_event_talks", event: "TestConf 2025", limit: 2)
    end
  end

  test "returns an error when the event is not found" do
    with_talks do
      assert_equal({error: "Event 'nope' not found. Use search_events to find its id."}, call("list_event_talks", event: "nope"))
    end
  end

  test "lists the matching events when a part of the title is ambiguous" do
    with_talks do |videos_file|
      directory = videos_file.sub("testconf-2025/videos.yml", "testconf-2026")
      FileUtils.mkdir_p(directory)
      File.write(File.join(directory, "event.yml"), %(---\nid: "testconf-2026"\ntitle: "TestConf 2026"\nkind: "conference"\n))

      assert_equal({error: "'testconf' matches 2 events, like testconf-2025, testconf-2026. Pass the id of one."}, call("list_event_talks", event: "testconf"))
    end
  end

  test "shows which talk a nested talk belongs to" do
    with_talks do
      assert_equal "lightning-talks-testconf-2025", call("search_talks", query: "nested")[:talks].first[:parent_id]
    end
  end

  test "updates an event" do
    with_talks do
      result = RecordTools.all.fetch("update_event").new.call(id: "testconf-2025", website: "https://testconf.example.com")

      assert_equal "https://testconf.example.com", result[:event]["website"]
      assert_equal "https://testconf.example.com", RecordTools.all.fetch("get_event").new.call(id: "testconf-2025")[:event]["website"]
    end
  end

  test "runs the model's validations when updating" do
    with_talks do
      error = RecordTools.all.fetch("update_event").new.call(id: "testconf-2025", end_date: "2025-04-01")[:error]

      assert_match(/\AValidation failed: .*must be on or before end_date/, error)
    end
  end

  test "gets a speaker by slug" do
    File.write(@sandboxed_speakers_file.path, %(---\n- name: "Matz"\n  github: "matz"\n  slug: "matz"\n))
    Static::Speaker.unload!

    assert_equal "Matz", RecordTools.all.fetch("get_speaker").new.call(slug: "matz")[:speaker]["name"]
  end

  test "gets all fields of a talk" do
    with_talks do
      result = call("get_talk", id: "matz-keynote-testconf-2025")

      assert_equal "data/testconf/testconf-2025/videos.yml", result[:file]
      assert_equal "The Keynote", result[:talk]["title"]
      assert_equal "English", result[:talk]["language"]
    end
  end

  test "updates only the passed fields" do
    with_talks do |videos_file|
      before = File.read(videos_file)

      result = call("update_talk", id: "matz-keynote-testconf-2025", slides_url: "https://example.com/slides")

      assert_nil result[:error]
      assert_equal [:slides_url], result[:updated]
      assert_equal "https://example.com/slides", result[:talk]["slides_url"]
      assert_equal before.lines, File.readlines(videos_file).reject { |line| line.include?("slides_url") }
    end
  end

  test "returns the new id when the update changes it, and adds unknown speakers" do
    with_talks do |videos_file|
      result = call("update_talk", id: "first-speaker-testconf-2025", speakers: ["Brand New Speaker"])

      assert_equal "brand-new-speaker-testconf-2025", result[:talk]["id"]
      assert_includes File.read(videos_file), %(id: "brand-new-speaker-testconf-2025")
      assert Static::Speaker.find_by(name: "Brand New Speaker")
    end
  end

  test "updates a talk nested in another talk" do
    with_talks do
      result = call("update_talk", id: "nested-speaker-testconf-2025", title: "A Better Title")

      assert_equal "A Better Title", result[:talk]["title"]
      assert_equal "A Better Title", call("get_talk", id: result[:talk]["id"])[:talk]["title"]
    end
  end

  test "writes nothing when the update breaks the schema" do
    with_talks do |videos_file|
      before = File.read(videos_file)

      assert_match(/\AValidation failed: .*date/, call("update_talk", id: "matz-keynote-testconf-2025", date: "tomorrow")[:error])
      assert_match(/\AValidation failed: .*language/, call("update_talk", id: "matz-keynote-testconf-2025", language: "Klingon")[:error])
      assert_equal before, File.read(videos_file)
    end
  end

  test "returns an error for an unknown talk and for an update without fields" do
    with_talks do
      assert_equal({error: "Talk 'nope' not found. Use search_talks to find its id."}, call("update_talk", id: "nope", title: "X"))
      assert_match(/\APass at least one field to change/, call("update_talk", id: "matz-keynote-testconf-2025")[:error])
    end
  end

  private

  def tools
    @tools ||= RecordTools.new(Static::Talk).tools
  end

  def call(name, **arguments)
    Static::Talk.unload!

    tools.fetch(name).new.call(**arguments)
  end

  def with_talks
    with_static_data_dir do |root|
      directory = File.join(root, "data/testconf/testconf-2025")
      FileUtils.mkdir_p(directory)
      File.write(File.join(root, "data/testconf/series.yml"), <<~YAML)
        ---
        id: "testconf"
        name: "TestConf"
        kind: "conference"
      YAML
      File.write(File.join(directory, "event.yml"), <<~YAML)
        ---
        id: "testconf-2025"
        title: "TestConf 2025"
        kind: "conference"
        location: "London, United Kingdom"
        timezone: "Europe/London"
        start_date: "2025-05-01"
        end_date: "2025-05-02"
      YAML
      File.write(File.join(directory, "videos.yml"), <<~YAML)
        ---
        - id: "first-speaker-testconf-2025"
          title: "The First Talk"
          description: ""
          speakers:
            - "First Speaker"
          date: "2025-05-01"
          video_provider: "scheduled"
          video_id: "first-speaker-testconf-2025"

        - id: "matz-keynote-testconf-2025"
          title: "The Keynote"
          description: ""
          kind: "keynote"
          language: "English"
          speakers:
            - "Matz"
          date: "2025-05-01"
          video_provider: "scheduled"
          video_id: "matz-keynote-testconf-2025"

        - id: "lightning-talks-testconf-2025"
          title: "Lightning Talks"
          description: ""
          kind: "lightning_talk"
          date: "2025-05-01"
          video_provider: "scheduled"
          video_id: "lightning-talks-testconf-2025"
          talks:
            - id: "nested-speaker-testconf-2025"
              title: "Nested Talk"
              description: ""
              speakers:
                - "Nested Speaker"
              date: "2025-05-01"
              video_provider: "parent"
              video_id: "nested-speaker-testconf-2025"
      YAML

      yield File.join(directory, "videos.yml")
    end
  end
end
