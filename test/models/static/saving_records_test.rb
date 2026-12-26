# frozen_string_literal: true

require "test_helper"
require "rake"

class Static::SavingRecordsTest < ActiveSupport::TestCase
  include StaticDataSandbox

  test "fix_all follows talks that a save moved to another position" do
    videos = [
      talk("alice-adams-testconf-2024", "10:00", "Alice Adams"),
      talk("carol-clark-testconf-2024", "11:00", "Carol Clark"),
      talk("wrong", "09:00", "Bob Brown", video_id: "tbd")
    ]

    with_project("testconf-2024" => videos) do
      Yerba::Record.fix_all(models: [Static::Talk], only: [Static::TalkIdValidator, Static::TalkVideoIdValidator])

      expected = %w[bob-brown-testconf-2024 alice-adams-testconf-2024 carol-clark-testconf-2024]
      assert_equal expected.map { |id| [id, id] }, read_talks("testconf-2024").map { |talk| talk.values_at("id", "video_id") }
    end
  end

  test "fix_all moves the thumbnails of the files it saved when a later file can't be saved" do
    broken = talk("wrong", "09:00", "Bob Brown").merge("language" => 12)

    with_project("testconf-2024" => [talk("wrong", "09:00", "Jane Doe")], "testconf-2025" => [broken]) do |root|
      thumbnails = File.join(root, "app/assets/images/thumbnails/testconf-2024")
      FileUtils.mkdir_p(thumbnails)
      FileUtils.touch(File.join(thumbnails, "wrong.webp"))

      assert_raises(Yerba::Error) { Yerba::Record.fix_all(models: [Static::Talk], only: Static::TalkIdValidator) }

      assert_equal ["jane-doe-testconf-2024"], read_talks("testconf-2024").pluck("id")
      assert_equal ["jane-doe-testconf-2024.webp"], Dir.children(thumbnails)
    end
  end

  test "fix_all renames a cued thumbnail only once its file is saved" do
    cued = talk("wrong", "09:00", "Jane Doe").merge("video_provider" => "youtube", "video_id" => "abcdefghijk", "published_at" => "2024-05-02T00:00:00Z", "start_cue" => "00:10", "end_cue" => "20:00")

    [["wrong.webp", cued.merge("language" => 12)], ["jane-doe-testconf-2024.webp", cued]].each do |expected, video|
      with_project("testconf-2024" => [video]) do |root|
        thumbnails = File.join(root, "app/assets/images/thumbnails/testconf-2024")
        FileUtils.mkdir_p(thumbnails)
        FileUtils.touch(File.join(thumbnails, "wrong.webp"))

        begin
          Yerba::Record.fix_all(models: [Static::Talk], only: Static::TalkIdValidator)
        rescue Yerba::Error
          assert_equal "wrong.webp", expected
        end

        assert_equal [expected], Dir.children(thumbnails)
      end
    end
  end

  test "fix_all skips files that don't parse and names them" do
    with_project("testconf-2024" => [talk("wrong", "09:00", "Jane Doe")], "testconf-2025" => []) do |root|
      path = File.join(root, "data/testconf/testconf-2025/videos.yml")
      File.write(path, "- id: \"broken\n  title: [\n")

      _output, warnings = capture_io { Yerba::Record.fix_all(models: [Static::Talk], only: Static::TalkIdValidator) }

      assert_includes warnings, path
      assert_equal ["jane-doe-testconf-2024"], read_talks("testconf-2024").pluck("id")
      assert_raises(Yerba::ParseError) { Static::Talk.all.to_a }
    end
  end

  test "fix_all fixes a meetup's date before the title built from it" do
    event = {"id" => "testrb-2027-03-01", "title" => "Test.rb Meetup March 2027", "kind" => "meetup", "location" => "Bern, Switzerland", "timezone" => "UTC", "description" => "", "start_date" => "2027-03-01", "end_date" => "2027-03-01", "date_precision" => "year"}

    with_project do |root|
      write(File.join(root, "data/testrb/series.yml"), {"id" => "testrb", "name" => "Test.rb", "kind" => "meetup"})
      path = write(File.join(root, "data/testrb/testrb-2027-03-01/event.yml"), event)

      Yerba::Record.fix_all(models: [Static::Event], only: [Static::MeetupTitleValidator, Static::DatePrecisionValidator])

      assert_equal ["2027-12-31", "Test.rb Meetup December 2027"], Yerba.parse_file(path).to_h.values_at("start_date", "title")
    end
  end

  test "save returns false when the schema rejects a change" do
    with_project("testconf-2024" => [talk("one", "09:00", "Jane Doe")]) do
      talk = Static::Talk.all.first
      talk["video_provider"] = "bogus"

      assert_equal false, talk.save
      assert_includes talk.errors.full_messages.sole, "bogus"
    end
  end

  test "save! validates every changed record of the file" do
    with_project("testconf-2024" => [talk("one", "09:00", "Jane Doe"), talk("two", "10:00", "Jane Doe")]) do
      talks = Static::Talk.all
      talks.first["title"] = "TODO"

      assert_equal false, talks.first.save
      assert_raises(Yerba::Record::RecordInvalid) { talks.last.save! }

      talks.last["title"] = "Better"
      assert_raises(Yerba::Record::RecordInvalid) { talks.last.save! }
      assert_equal ["Talk", "Talk"], read_talks("testconf-2024").pluck("title")
    end
  end

  test "building a record doesn't lose track of the changed and built ones" do
    with_project("testconf-2024" => [talk("one", "09:00", "Jane Doe")]) do |root|
      path = File.join(root, "data/testconf/testconf-2024/videos.yml")

      changed = Static::Talk.in_file(path)
      changed.first["title"] = "TODO"
      changed.build(talk("two", "10:00", "Jane Doe"))
      assert_raises(Yerba::Record::RecordInvalid) { changed.save! }

      shifted = Static::Talk.in_file(path)
      shifted.build(talk("two", "10:00", "Jane Doe").merge("title" => "TODO"))
      shifted.build(talk("three", "11:00", "Jane Doe"), at: 0)
      assert_raises(Yerba::Record::RecordInvalid) { shifted.save! }

      duplicate = Static::Talk.in_file(path)
      built = duplicate.build(talk("one", "10:00", "Jane Doe").merge("title" => "TODO"))
      assert_equal "TODO", built.title
      assert_raises(Yerba::Record::RecordInvalid) { duplicate.save! }

      assert_equal %w[one], read_talks("testconf-2024").pluck("id")
    end
  end

  test "nested records are validated through every way to save them, and a refused one isn't written later" do
    with_project do |root|
      path = write(File.join(root, "data/testconf/testconf-2024/sponsors.yml"), [{"tiers" => [{"name" => "Gold", "level" => 1, "sponsors" => [sponsor("Acme")]}, {"name" => "Silver", "level" => 2, "sponsors" => []}]}])
      sponsors = Static::Sponsor.in_file(path)
      tier = sponsors.first.tiers.first

      assert_raises(Yerba::Record::RecordInvalid) { tier.sponsors.create(sponsor("Foo", slug: "wrong")) }
      tier.sponsors.create(sponsor("Bar"))
      assert_equal %w[acme bar], Static::Sponsor.in_file(path).first.tiers.first.sponsors.pluck(:slug)

      silver = sponsors.first.tiers.to_a.last
      silver.delete("sponsors")
      assert_raises(Yerba::Record::RecordInvalid) { silver.sponsors.create(sponsor("Foo", slug: "wrong")) }
      assert_not silver.key?("sponsors")

      tier.sponsors.first["slug"] = "wrong"
      assert_raises(Yerba::Record::RecordInvalid) { tier.sponsors.save! }
      assert_raises(Yerba::Record::RecordInvalid) { sponsors.save! }
      assert_raises(Yerba::Record::RecordInvalid) { sponsors.first.save! }
    end
  end

  test "records built in a file that doesn't exist yet are validated" do
    with_project do |root|
      path = File.join(root, "data/testconf/testconf-2024/videos.yml")
      talks = Static::Talk.in_file(path)

      talks.build(talk("one", "09:00", "Jane Doe").merge("title" => "TODO"))

      assert_raises(Yerba::Record::RecordInvalid) { talks.save! }
    end
  end

  test "talk_ids:backfill_old_ids writes the old_id of a renamed talk without a recording" do
    with_project("testconf-2024" => [talk("new-testconf-2024", "09:00", "Jane Doe", video_id: "old-testconf-2024")]) do |root|
      baseline = Yerba::Document.from([talk("old-testconf-2024", "09:00", "Jane Doe")])

      Static::Validators::TalkRenames.stub(:baseline_file, baseline) { capture_io { run_task("talk_ids:backfill_old_ids") } }

      assert_equal "old-testconf-2024", read_talks("testconf-2024").sole["old_id"]
    end
  end

  test "event_recordings_published_date:fix writes the other events when one is invalid" do
    with_project do |root|
      events = %w[a b c].to_h do |id|
        event = {"id" => id, "title" => "TestConf", "kind" => "meetup", "location" => "Bern, Switzerland", "timezone" => "UTC", "description" => "", "start_date" => "2024-05-01", "end_date" => "2024-05-01", "recordings_published_date" => "2024-06-01"}
        event = event.merge("kind" => "conference", "end_date" => "2024-04-01") if id == "b"

        [id, write(File.join(root, "data/testconf", id, "event.yml"), event)]
      end

      output, _warnings = capture_io { assert_raises(SystemExit) { run_task("event_recordings_published_date:fix") } }

      assert_includes output, "data/testconf/b/event.yml: not written"
      assert_equal [false, true, false], events.values.map { |path| Yerba.parse_file(path).to_h.key?("recordings_published_date") }
    end
  end

  private

  def with_project(videos = {})
    with_static_data_dir do |root|
      root = File.realpath(root)
      FileUtils.cp(Rails.root.join("Yerbafile"), root)
      FileUtils.mkdir_p(File.join(root, "lib"))
      FileUtils.cp_r(Rails.root.join("lib/schemas"), File.join(root, "lib/schemas"))
      StaticDataSandbox.models.each { |model| model.root = root }

      write(File.join(root, "data/testconf/series.yml"), {"id" => "testconf", "name" => "TestConf"})
      videos.each do |event_id, talks|
        write(File.join(root, "data/testconf", event_id, "event.yml"), {"id" => event_id, "title" => event_id})
        write(File.join(root, "data/testconf", event_id, "videos.yml"), talks)
      end

      @root = root
      Dir.chdir(root) { Static::TalkIdValidator.stub(:baseline_file, nil) { yield root } }
    end
  end

  def run_task(name)
    Rake.with_application do
      load Rails.root.join("lib/tasks/#{name.split(":").first}.rake")
      Rake::Task[name].execute
    end
  end

  def write(path, content)
    FileUtils.mkdir_p(File.dirname(path))
    Yerba::Document.from(content).save_to!(path)

    path
  end

  def read_talks(event_id)
    Yerba.parse_file(File.join(@root, "data/testconf", event_id, "videos.yml")).to_a
  end

  def talk(id, time, speaker, video_id: id)
    {"id" => id, "title" => "Talk", "date" => "2024-05-01", "start_time" => time, "end_time" => time.sub(":00", ":30"), "description" => "", "video_provider" => "scheduled", "video_id" => video_id, "speakers" => [speaker]}
  end

  def sponsor(name, slug: name.parameterize)
    {"name" => name, "website" => "https://#{name.downcase}.test", "slug" => slug}
  end
end
