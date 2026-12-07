# frozen_string_literal: true

require "test_helper"

class Static::Validators::SpeakerLanguageTest < ActiveSupport::TestCase
  include StaticDataSandbox

  setup { Static::Validators::SpeakerLanguage.reset! }
  teardown { Static::Validators::SpeakerLanguage.reset! }

  test "applicable? returns true for a videos.yml file" do
    with_temp_videos([]) do |path|
      assert Static::Validators::SpeakerLanguage.new(file_path: path).applicable?
    end
  end

  test "flags a new talk without a language by a speaker without earlier talks" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2024", "title" => "A", "speakers" => ["Jane Testspeaker"]}
    ]

    with_temp_videos(videos) do |path|
      errors = errors_for(path, baseline_ids: [])

      assert_equal 1, errors.size
      assert_equal %(The new talk "jane-testspeaker-testconf-2024" doesn't set a "language", but "Jane Testspeaker" has no earlier talks, so English can't be assumed. Please add it explicitly, e.g. with `bundle exec yerba set #{path} "[0].language" "English" --if-missing && bundle exec yerba apply #{path}`, or run `bin/rails talk_languages:backfill` to detect it from the talk's YouTube captions.), errors.first.message
    end
  end

  test "does not flag a new talk by a new speaker that sets a language" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2024", "title" => "A", "speakers" => ["Jane Testspeaker"], "language" => "English"}
    ]

    with_temp_videos(videos) do |path|
      assert_empty errors_for(path, baseline_ids: [])
    end
  end

  test "does not flag a new talk without a language by a speaker with an earlier English talk" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2023", "title" => "A", "speakers" => ["Jane Testspeaker"]},
      {"id" => "jane-testspeaker-testconf-2024", "title" => "B", "speakers" => ["Jane Testspeaker"]}
    ]

    with_temp_videos(videos) do |path|
      assert_empty errors_for(path, baseline_ids: ["jane-testspeaker-testconf-2023"])
    end
  end

  test "flags a new talk without a language by a speaker who only gave talks in other languages" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2022", "title" => "A", "speakers" => ["Jane Testspeaker"], "language" => "Japanese"},
      {"id" => "jane-testspeaker-testconf-2023", "title" => "B", "speakers" => ["Jane Testspeaker"], "language" => "Spanish"},
      {"id" => "jane-testspeaker-testconf-2024", "title" => "C", "speakers" => ["Jane Testspeaker"]}
    ]

    with_temp_videos(videos) do |path|
      errors = errors_for(path, baseline_ids: ["jane-testspeaker-testconf-2022", "jane-testspeaker-testconf-2023"])

      assert_equal 1, errors.size
      assert_includes errors.first.message, %("jane-testspeaker-testconf-2024")
      assert_includes errors.first.message, %("Jane Testspeaker" only gave talks in Japanese and Spanish so far)
      assert_includes errors.first.message, %("[2].language" "English" --if-missing)
    end
  end

  test "suggests the speaker's language when they only gave talks in one other language" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2023", "title" => "A", "speakers" => ["Jane Testspeaker"], "language" => "Japanese"},
      {"id" => "jane-testspeaker-testconf-2024", "title" => "B", "speakers" => ["Jane Testspeaker"]}
    ]

    with_temp_videos(videos) do |path|
      errors = errors_for(path, baseline_ids: ["jane-testspeaker-testconf-2023"])

      assert_equal 1, errors.size
      assert_includes errors.first.message, %(`bundle exec yerba set #{path} "[1].language" "Japanese" --if-missing && bundle exec yerba apply #{path}`)
    end
  end

  test "does not flag a new talk in a new language as long as it sets the language" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2023", "title" => "A", "speakers" => ["Jane Testspeaker"], "language" => "Japanese"},
      {"id" => "jane-testspeaker-testconf-2024", "title" => "B", "speakers" => ["Jane Testspeaker"], "language" => "English"}
    ]

    with_temp_videos(videos) do |path|
      assert_empty errors_for(path, baseline_ids: ["jane-testspeaker-testconf-2023"])
    end
  end

  test "flags a new talk when only one of its speakers is new" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2023", "title" => "A", "speakers" => ["Jane Testspeaker"]},
      {"id" => "jane-testspeaker-john-testspeaker-testconf-2024", "title" => "B", "speakers" => ["Jane Testspeaker", "John Testspeaker"]}
    ]

    with_temp_videos(videos) do |path|
      errors = errors_for(path, baseline_ids: ["jane-testspeaker-testconf-2023"])

      assert_equal 1, errors.size
      assert_includes errors.first.message, %("John Testspeaker" has no earlier talks)
      assert_not_includes errors.first.message, "Jane Testspeaker"
    end
  end

  test "does not count other new talks as earlier talks" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2024-day-1", "title" => "A", "speakers" => ["Jane Testspeaker"]},
      {"id" => "jane-testspeaker-testconf-2024-day-2", "title" => "B", "speakers" => ["Jane Testspeaker"]}
    ]

    with_temp_videos(videos) do |path|
      assert_equal 2, errors_for(path, baseline_ids: []).size
    end
  end

  test "does not flag talks of the baseline, also when they were renamed" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2023", "title" => "A", "speakers" => ["Jane Testspeaker"]},
      {"id" => "jane-testspeaker-keynote-testconf-2024", "old_id" => "jane-testspeaker-testconf-2024", "title" => "B", "speakers" => ["Jane Testspeaker"]}
    ]

    with_temp_videos(videos) do |path|
      assert_empty errors_for(path, baseline_ids: ["jane-testspeaker-testconf-2023", "jane-testspeaker-testconf-2024"])
    end
  end

  test "flags new nested talks but not their parent" do
    videos = [
      {
        "id" => "lightning-talks-testconf-2024",
        "title" => "Lightning Talks",
        "speakers" => ["Jane Testspeaker"],
        "talks" => [
          {"id" => "john-testspeaker-lightning-talk-testconf-2024", "title" => "Lightning Talk: B", "speakers" => ["John Testspeaker"]}
        ]
      }
    ]

    with_temp_videos(videos) do |path|
      errors = errors_for(path, baseline_ids: [])

      assert_equal 1, errors.size
      assert_includes errors.first.message, %("john-testspeaker-lightning-talk-testconf-2024")
      assert_includes errors.first.message, %("[0].talks[0].language" "English" --if-missing)
    end
  end

  test "does not flag talks without speakers" do
    videos = [
      {"id" => "panel-testconf-2024", "title" => "Panel"}
    ]

    with_temp_videos(videos) do |path|
      assert_empty errors_for(path, baseline_ids: [])
    end
  end

  test "does not flag anything without a baseline" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2024", "title" => "A", "speakers" => ["Jane Testspeaker"]}
    ]

    with_temp_videos(videos) do |path|
      Static::Validators::SpeakerLanguage.stub(:baseline_ref, nil) do
        assert_empty Static::Validators::SpeakerLanguage.new(file_path: path).errors
      end
    end
  end

  test "does not flag files that did not change since the baseline" do
    videos = [
      {"id" => "jane-testspeaker-testconf-2024", "title" => "A", "speakers" => ["Jane Testspeaker"]}
    ]

    with_temp_videos(videos) do |path|
      assert_empty errors_for(path, baseline_ids: [], changed_paths: Set.new)
    end
  end

  private

  def errors_for(path, baseline_ids:, changed_paths: nil)
    validator = Static::Validators::SpeakerLanguage

    validator.stub(:baseline_ref, "abc123") do
      validator.stub(:baseline_talk_ids, baseline_ids.to_set) do
        validator.stub(:changed_paths, changed_paths) do
          validator.new(file_path: path).errors
        end
      end
    end
  end

  def with_temp_videos(videos)
    with_static_data_dir do |root|
      path = File.join(root, "data", "testconf", "testconf-2024", "videos.yml")
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, Yerba::Document.from(videos).to_s)

      yield path
    end
  end
end
