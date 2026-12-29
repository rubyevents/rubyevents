# frozen_string_literal: true

require "test_helper"

class Static::TalkIdValidatorTest < ActiveSupport::TestCase
  include StaticDataSandbox

  test "does not flag talks whose ids match the expected ids" do
    assert_no_id_errors [
      {"id" => "jane-doe-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]},
      {"id" => "jose-garcia-john-smith-testconf-2024", "title" => "Pairing", "speakers" => ["José García", "John Smith"]}
    ]
  end

  test "flags a talk whose id does not match the expected id" do
    errors = id_errors([{"id" => "jane-doe-somewhere-else", "title" => "Building Things", "speakers" => ["Jane Doe"]}])

    assert_equal ["jane-doe-somewhere-else"], errors.keys
    assert_equal [%(id "jane-doe-somewhere-else" does not match the expected id "jane-doe-testconf-2024". Run `bin/rails validate:fix` to rename it, rename any thumbnails, and keep the current id as old_id if needed.)], errors.values.first
  end

  test "does not check the id of a talk that isn't in a file" do
    assert_empty id_messages(Static::Talk.new("id" => "anything", "title" => "Building Things", "speakers" => ["Jane Doe"]))
  end

  test "points at the id" do
    raw = <<~YAML
      ---
      - title: "Building Things"
        id: "wrong"
        speakers:
          - "Jane Doe"
    YAML

    with_talks(raw) do |talks|
      talk = talks.find_by(id: "wrong")
      talk.valid?(:lint)

      assert_equal 3, talk.error_location(talk.errors.where(:id).first).start_line
    end
  end

  test "adds the kind after the speakers" do
    assert_no_id_errors [{"id" => "jane-doe-keynote-testconf-2024", "title" => "Building Things", "kind" => "keynote", "speakers" => ["Jane Doe"]}]
  end

  test "does not infer the kind from the title" do
    errors = id_errors([{"id" => "jane-doe-keynote-testconf-2024", "title" => "Opening Keynote", "speakers" => ["Jane Doe"]}])

    assert_includes errors.values.sole.sole, %(expected id "jane-doe-testconf-2024")
  end

  test "uses the kind and title for more than two speakers" do
    assert_no_id_errors [{"id" => "keynote-building-things-testconf-2024", "title" => "Building Things", "kind" => "keynote", "speakers" => ["A B", "C D", "E F"]}]
  end

  test "uses the title alone when it contains the kind" do
    assert_no_id_errors [{"id" => "opening-keynote-testconf-2024", "title" => "Opening Keynote", "kind" => "keynote"}]
  end

  test "adds the title when talks share a base id" do
    assert_no_id_errors [
      {"id" => "jane-doe-building-things-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]},
      {"id" => "jane-doe-breaking-things-testconf-2024", "title" => "Breaking Things", "speakers" => ["Jane Doe"]}
    ]
  end

  test "flags shared base ids that are missing the title" do
    messages = with_talks([
      {"id" => "jane-doe-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]},
      {"id" => "jane-doe-testconf-2024", "title" => "Breaking Things", "speakers" => ["Jane Doe"]}
    ]) { |talks| talks.to_a.flat_map { |talk| id_messages(talk) }.grep(/expected id/) }

    assert_equal 2, messages.size
    assert_includes messages.first, %(expected id "jane-doe-building-things-testconf-2024")
    assert_includes messages.last, %(expected id "jane-doe-breaking-things-testconf-2024")
  end

  test "numbers ids when the titles collide too" do
    assert_no_id_errors [
      {"id" => "jane-doe-building-things-1-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]},
      {"id" => "jane-doe-building-things-2-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]}
    ]
  end

  test "accepts numbered ids in any order, but not without a number" do
    assert_no_id_errors [
      {"id" => "jane-doe-building-things-2-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]},
      {"id" => "jane-doe-building-things-1-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]}
    ]

    errors = id_errors([
      {"id" => "jane-doe-building-things-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]},
      {"id" => "jane-doe-building-things-2-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]}
    ])

    assert_equal ["jane-doe-building-things-testconf-2024"], errors.keys
  end

  test "does not repeat the title when it is already part of the base id" do
    assert_no_id_errors [
      {"id" => "opening-keynote-1-testconf-2024", "title" => "Opening Keynote", "kind" => "keynote"},
      {"id" => "opening-keynote-2-testconf-2024", "title" => "Opening Keynote", "kind" => "keynote"}
    ]
  end

  test "does not repeat the kind when the title starts with it" do
    assert_no_id_errors [
      {"id" => "jane-doe-keynote-foo-testconf-2024", "title" => "Keynote: Foo", "kind" => "keynote", "speakers" => ["Jane Doe"]},
      {"id" => "jane-doe-keynote-bar-testconf-2024", "title" => "Keynote: Bar", "kind" => "keynote", "speakers" => ["Jane Doe"]}
    ]
  end

  test "ignores TODO placeholder speakers" do
    assert_no_id_errors [{"id" => "building-things-testconf-2024", "title" => "Building Things", "speakers" => ["TODO"]}]
  end

  test "accepts the event slug alone when the title can't be parameterized" do
    assert_no_id_errors [{"id" => "testconf-2024", "title" => "開会", "speakers" => []}]
  end

  test "checks nested talks" do
    errors = id_errors([
      {
        "id" => "opening-keynote-testconf-2024",
        "title" => "Opening Keynote",
        "kind" => "keynote",
        "talks" => [
          {"id" => "jane-doe-wrong", "title" => "Building Things", "speakers" => ["Jane Doe"]}
        ]
      }
    ])

    assert_equal ["jane-doe-wrong"], errors.keys
    assert_includes errors["jane-doe-wrong"].sole, %(expected id "jane-doe-testconf-2024")
  end

  test "old_id does not affect validation" do
    assert_no_id_errors [{"id" => "jane-doe-testconf-2024", "old_id" => "jane-doe-somewhere-else", "title" => "Building Things", "speakers" => ["Jane Doe"]}]
  end

  test "adds the title when speakers with different names share a base id" do
    assert_no_id_errors [
      {"id" => "jane-doe-building-things-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]},
      {"id" => "jane-doe-breaking-things-testconf-2024", "title" => "Breaking Things", "speakers" => ["Jane", "Doe"]}
    ]
  end

  test "checks talks at meetup events against the meetup's slug" do
    errors = id_errors([{"id" => "some-freeform-meetup-id", "title" => "Building Things", "speakers" => ["Jane Doe"]}], event: {"id" => "testconf-2024", "kind" => "meetup"})

    assert_equal ["some-freeform-meetup-id"], errors.keys
    assert_includes errors.values.first.sole, %(expected id "jane-doe-testconf-2024")
  end

  test "fixes bad ids by renaming them without old_id when they were never committed" do
    videos = [
      {"id" => "wrong", "title" => "Fixing in Validators", "speakers" => ["Rachael Wright-Munn"]},
      {"id" => "f8-testconf-2024", "title" => "Tharax", "speakers" => ["f8"]}
    ]

    with_talks(videos) do |_talks, path|
      fix(path)

      talk = Static::Talk.in_file(path).find_by(id: "rachael-wright-munn-testconf-2024")
      assert talk
      assert_not talk.key?("old_id")
      assert Static::Talk.in_file(path).find_by(id: "f8-testconf-2024")
    end
  end

  test "adds old_id when fixing an id that was committed" do
    videos = [{"id" => "wrong", "title" => "Fixing in Validators", "speakers" => ["Rachael Wright-Munn"]}]

    with_talks(videos) do |_talks, path|
      with_baseline(%(---\n- id: "wrong"\n  title: "Fixing in Validators"\n)) { fix(path) }

      assert_equal "wrong", Static::Talk.in_file(path).find_by(id: "rachael-wright-munn-testconf-2024")["old_id"]
    end
  end

  test "replaces an existing old_id with the committed id when fixing an id" do
    videos = [{"id" => "wrong", "old_id" => "some-legacy-id", "title" => "Fixing in Validators", "speakers" => ["Rachael Wright-Munn"]}]

    with_talks(videos) do |_talks, path|
      with_baseline(%(---\n- id: "wrong"\n  old_id: "some-legacy-id"\n)) { fix(path) }

      assert_equal "wrong", Static::Talk.in_file(path).find_by(id: "rachael-wright-munn-testconf-2024")["old_id"]
    end
  end

  test "keeps an existing old_id when the current id was never committed" do
    videos = [{"id" => "wrong", "old_id" => "some-legacy-id", "title" => "Fixing in Validators", "speakers" => ["Rachael Wright-Munn"]}]

    with_talks(videos) do |_talks, path|
      Static::TalkIdValidator.stub(:baseline_talk_ids, Set.new) do
        with_baseline(%(---\n- id: "other-talk"\n)) { fix(path) }
      end

      assert_equal "some-legacy-id", Static::Talk.in_file(path).find_by(id: "rachael-wright-munn-testconf-2024")["old_id"]
    end
  end

  test "adds old_id when fixing an id that was committed in another file" do
    videos = [{"id" => "jane-doe-testrb-meetup-january-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]}]

    with_talks(videos) do |_talks, path|
      Static::TalkIdValidator.stub(:baseline_talk_ids, Set["jane-doe-testrb-meetup-january-2024"]) do
        with_baseline(%(---\n- id: "other-talk"\n)) { fix(path) }
      end

      assert_equal "jane-doe-testrb-meetup-january-2024", Static::Talk.in_file(path).find_by(id: "jane-doe-testconf-2024")["old_id"]
    end
  end

  test "removes old_id when it matches the id the talk is being fixed to" do
    videos = [{"id" => "wrong", "old_id" => "rachael-wright-munn-testconf-2024", "title" => "Fixing in Validators", "speakers" => ["Rachael Wright-Munn"]}]

    with_talks(videos) do |_talks, path|
      with_baseline(%(---\n- id: "other-talk"\n)) { fix(path) }

      talk = Static::Talk.in_file(path).find_by(id: "rachael-wright-munn-testconf-2024")
      assert_not talk.key?("old_id"), "old_id should be removed, not left as null"
      assert_not_includes File.read(path), "old_id"
    end
  end

  test "fixes the video_id of a non-watchable talk when it matches the renamed id" do
    videos = [{"id" => "wrong", "video_id" => "wrong", "video_provider" => "scheduled", "title" => "Fixing in Validators", "speakers" => ["Rachael Wright-Munn"]}]

    with_talks(videos) do |_talks, path|
      fixes = fix(path)

      assert_equal [["rachael-wright-munn-testconf-2024", 1]], fixes.map { |record, _validator, changes| [record.id, changes] }
      assert_equal "rachael-wright-munn-testconf-2024", Static::Talk.in_file(path).find_by(id: "rachael-wright-munn-testconf-2024").video_id
    end
  end

  test "does not save the file when no ids need fixing" do
    videos = [{"id" => "jane-doe-testconf-2024", "title" => "Building Things", "speakers" => ["Jane Doe"]}]

    with_talks(videos) do |_talks, path|
      original_content = File.read(path)

      assert_empty fix(path)
      assert_equal original_content, File.read(path), "fix should not write a file it has nothing to fix"
    end
  end

  test "renames thumbnail files when fixing an id" do
    with_talks(thumbnail_videos) do |_talks, path, root|
      thumbnails = thumbnails_dir(root)
      File.write(File.join(thumbnails, "wrong.webp"), "webp")

      fix(path)

      assert File.exist?(File.join(thumbnails, "rachael-wright-munn-testconf-2024.webp"))
      assert_not File.exist?(File.join(thumbnails, "wrong.webp"))
    end
  end

  test "moves the thumbnail of a talk cut from a shared recording when fixing its id" do
    videos = [{"id" => "wrong", "title" => "Fixing in Validators", "speakers" => ["Rachael Wright-Munn"], "start_cue" => "01:00", "end_cue" => "20:00", "video_provider" => "youtube", "video_id" => "abcdefghijk"}]

    with_talks(videos) do |_talks, path, root|
      thumbnails = thumbnails_dir(root)
      File.write(File.join(thumbnails, "wrong.webp"), "webp")

      fix(path)

      assert File.exist?(File.join(thumbnails, "rachael-wright-munn-testconf-2024.webp"))
      assert_not File.exist?(File.join(thumbnails, "wrong.webp"))
      assert_equal "abcdefghijk", Static::Talk.in_file(path).find_by(id: "rachael-wright-munn-testconf-2024").video_id
    end
  end

  test "renames a thumbnail directory when fixing an id" do
    with_talks(thumbnail_videos) do |_talks, path, root|
      thumbnails = thumbnails_dir(root)
      FileUtils.mkdir_p(File.join(thumbnails, "wrong"))
      File.write(File.join(thumbnails, "wrong", "lightning.webp"), "webp")

      fix(path)

      assert File.exist?(File.join(thumbnails, "rachael-wright-munn-testconf-2024", "lightning.webp"))
      assert_not Dir.exist?(File.join(thumbnails, "wrong"))
    end
  end

  test "does not clobber an existing thumbnail or directory when fixing an id" do
    with_talks(thumbnail_videos) do |_talks, path, root|
      thumbnails = thumbnails_dir(root)
      File.write(File.join(thumbnails, "wrong.webp"), "new")
      FileUtils.mkdir_p(File.join(thumbnails, "wrong"))
      File.write(File.join(thumbnails, "rachael-wright-munn-testconf-2024.webp"), "keep-file")
      FileUtils.mkdir_p(File.join(thumbnails, "rachael-wright-munn-testconf-2024"))
      File.write(File.join(thumbnails, "rachael-wright-munn-testconf-2024", "talk.webp"), "keep-dir")

      fix(path)

      assert_equal "keep-file", File.read(File.join(thumbnails, "rachael-wright-munn-testconf-2024.webp"))
      assert_equal "keep-dir", File.read(File.join(thumbnails, "rachael-wright-munn-testconf-2024", "talk.webp"))
      assert File.exist?(File.join(thumbnails, "wrong.webp")), "a file whose target exists stays behind"
      assert Dir.exist?(File.join(thumbnails, "wrong")), "a directory whose target exists stays behind"
    end
  end

  private

  def assert_no_id_errors(videos, event: nil)
    assert_empty id_errors(videos, event: event)
  end

  # {talk id => id error messages}, for the talks with id errors
  def id_errors(videos, event: nil)
    with_talks(videos, event: event) do |talks|
      talks.to_a.to_h { |talk| [talk.id, id_messages(talk)] }.reject { |_id, messages| messages.empty? }
    end
  end

  def id_messages(talk)
    talk.valid?(:lint)
    talk.errors.full_messages_for(:id).map { |message| message.gsub(/\e\[[\d;]*m/, "") }
  end

  def fix(path)
    Yerba::Record.fix_all(Static::Talk.in_file(path), only: Static::TalkIdValidator)
  end

  def with_baseline(yaml, &block)
    Static::TalkIdValidator.stub(:baseline_file, ->(_path) { Yerba.parse(yaml) }, &block)
  end

  def thumbnail_videos
    [{"id" => "wrong", "title" => "Fixing in Validators", "speakers" => ["Rachael Wright-Munn"], "video_provider" => "not_recorded", "video_id" => "wrong"}]
  end

  def thumbnails_dir(root)
    File.join(root, "app", "assets", "images", "thumbnails", "testconf-2024").tap { |dir| FileUtils.mkdir_p(dir) }
  end

  def with_talks(videos, event: nil)
    with_static_data_dir do |root|
      path = File.join(root, "data", "testconf", "testconf-2024", "videos.yml")
      FileUtils.mkdir_p(File.dirname(path))
      videos.is_a?(String) ? File.write(path, videos) : Yerba::Document.from(videos).save_to!(path)
      Yerba::Document.from(event).save_to!(File.join(File.dirname(path), "event.yml")) if event

      yield Static::Talk.in_file(path), path, root
    end
  end
end
