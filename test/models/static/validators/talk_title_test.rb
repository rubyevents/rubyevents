# frozen_string_literal: true

require "test_helper"

class Static::Validators::TalkTitleTest < ActiveSupport::TestCase
  include StaticDataSandbox

  test "applicable? returns false for an event.yml file" do
    file = Dir.glob(Rails.root.join("data/**/event.yml")).first

    assert_not Static::Validators::TalkTitle.new(file_path: file).applicable?
  end

  test "does not flag a real title" do
    with_temp_video([talk("TODO-driven development")]) do |path|
      assert_empty Static::Validators::TalkTitle.new(file_path: path).errors
    end
  end

  test "flags TODO, TBD and TBA titles, whatever their case" do
    with_temp_video([talk("TODO"), talk("tbd"), talk(" TBA. ")]) do |path|
      errors = Static::Validators::TalkTitle.new(file_path: path).errors

      assert_equal [
        %(title "TODO" is a placeholder. Until the talk's title is known, use "Talk by Jane Doe". Run `bin/rails validate:fix` to rename it.),
        %(title "tbd" is a placeholder. Until the talk's title is known, use "Talk by Jane Doe". Run `bin/rails validate:fix` to rename it.),
        %(title " TBA. " is a placeholder. Until the talk's title is known, use "Talk by Jane Doe". Run `bin/rails validate:fix` to rename it.)
      ], errors.map(&:message)
    end
  end

  test "names the talk after its kind" do
    with_temp_video([talk("TBA", kind: "keynote"), talk("TBA", kind: "lightning_talk")]) do |path|
      errors = Static::Validators::TalkTitle.new(file_path: path).errors

      assert_includes errors.first.message, %(use "Keynote by Jane Doe")
      assert_includes errors.last.message, %(use "Lightning Talk by Jane Doe")
    end
  end

  test "names every known speaker and leaves out placeholder speakers" do
    with_temp_video([talk("TODO", speakers: ["Jane Doe", "TODO", "John Doe"])]) do |path|
      errors = Static::Validators::TalkTitle.new(file_path: path).errors

      assert_includes errors.first.message, %(use "Talk by Jane Doe and John Doe")
    end
  end

  test "does not flag a TODO title when the speaker isn't known either" do
    with_temp_video([talk("TODO", speakers: ["TODO"]), talk("TODO", speakers: [])]) do |path|
      assert_empty Static::Validators::TalkTitle.new(file_path: path).errors
    end
  end

  test "flags TBD and TBA titles even when the speaker isn't known" do
    with_temp_video([talk("TBD", speakers: ["TODO"]), talk("TBA", speakers: []), talk("todo", speakers: ["TODO"])]) do |path|
      errors = Static::Validators::TalkTitle.new(file_path: path).errors

      assert_equal [
        %(title "TBD" should be "TODO" while neither the talk's title nor its speaker is known. Run `bin/rails validate:fix` to rename it.),
        %(title "TBA" should be "TODO" while neither the talk's title nor its speaker is known. Run `bin/rails validate:fix` to rename it.),
        %(title "todo" should be "TODO" while neither the talk's title nor its speaker is known. Run `bin/rails validate:fix` to rename it.)
      ], errors.map(&:message)
    end
  end

  test "checks nested talks" do
    videos = [{"title" => "Lightning Talks", "video_provider" => "children", "talks" => [talk("TODO", kind: "lightning_talk")]}]

    with_temp_video(videos) do |path|
      errors = Static::Validators::TalkTitle.new(file_path: path).errors

      assert_includes errors.first.message, %(use "Lightning Talk by Jane Doe")
    end
  end

  test "fix renames placeholder titles" do
    with_temp_video([talk("TODO"), talk("Ruby is fun"), talk("TBA", speakers: ["TODO"]), talk("TODO", speakers: ["TODO"])]) do |path|
      assert_equal({changed: 2, file_path: path}, Static::Validators::TalkTitle.new(file_path: path).fix)
      assert_equal ["Talk by Jane Doe", "Ruby is fun", "TODO", "TODO"], Yerba.parse_file(path).to_a.map { |video| video["title"] }
    end
  end

  test "fix does nothing when no title is a placeholder" do
    with_temp_video([talk("Ruby is fun")]) do |path|
      assert_nil Static::Validators::TalkTitle.new(file_path: path).fix
    end
  end

  private

  def talk(title, kind: nil, speakers: ["Jane Doe"])
    {"title" => title, "kind" => kind, "video_provider" => "not_recorded", "speakers" => speakers}.compact
  end

  def with_temp_video(videos)
    with_static_data_dir do |root|
      path = File.join(root, "data", "testconf", "testconf-2024", "videos.yml")
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, Yerba::Document.from(videos).to_s)

      yield path
    end
  end
end
