# frozen_string_literal: true

require "test_helper"

class Static::TalkTitleValidatorTest < ActiveSupport::TestCase
  include StaticDataSandbox

  test "does not flag a real title" do
    assert_nil title_error("TODO-driven development")
  end

  test "flags TODO, TBD and TBA titles, whatever their case" do
    ["TODO", "tbd", " TBA. "].each do |title|
      assert_equal %(title "#{title}" is a placeholder. Until the talk's title is known, use "Talk by Jane Doe". Run `bin/rails validate:fix` to rename it.), title_error(title)
    end
  end

  test "names the talk after its kind" do
    assert_includes title_error("TBA", kind: "keynote"), %(use "Keynote by Jane Doe")
    assert_includes title_error("TBA", kind: "lightning_talk"), %(use "Lightning Talk by Jane Doe")
  end

  test "names every known speaker and leaves out placeholder speakers" do
    assert_includes title_error("TODO", speakers: ["Jane Doe", "TODO", "John Doe"]), %(use "Talk by Jane Doe and John Doe")
  end

  test "does not flag a TODO title when the speaker isn't known either" do
    assert_nil title_error("TODO", speakers: ["TODO"])
    assert_nil title_error("TODO", speakers: [])
  end

  test "flags other placeholders even when the speaker isn't known" do
    ["TBD", "TBA", "todo"].each do |title|
      assert_equal %(title "#{title}" should be "TODO" while neither the talk's title nor its speaker is known. Run `bin/rails validate:fix` to rename it.), title_error(title, speakers: ["TODO"])
    end
  end

  test "checks nested talks" do
    with_videos([{"title" => "Lightning Talks", "video_provider" => "children", "talks" => [talk("TODO", kind: "lightning_talk")]}]) do |path|
      nested = Static::Talk.in_file(path).to_a.last
      nested.valid?

      assert_includes nested.errors.full_messages_for(:title).sole, %(use "Lightning Talk by Jane Doe")
    end
  end

  test "fix renames placeholder titles" do
    with_videos([talk("TODO"), talk("Ruby is fun"), talk("TBA", speakers: ["TODO"]), talk("TODO", speakers: ["TODO"])]) do |path|
      fixes = Yerba::Record.fix_all(Static::Talk.in_file(path), only: Static::TalkTitleValidator)

      assert_equal 2, fixes.sum(&:last)
      assert_equal ["Talk by Jane Doe", "Ruby is fun", "TODO", "TODO"], Static::Talk.in_file(path).map(&:title)
      assert_empty Yerba::Record.fix_all(Static::Talk.in_file(path), only: Static::TalkTitleValidator)
    end
  end

  test "fix_all renames every title of a file before it builds ids from them" do
    speakers = ["A B", "C D", "E F"]
    videos = [
      {"id" => "real-title-testconf-2024", "title" => "Real Title", "speakers" => speakers},
      {"id" => "todo-testconf-2024", "title" => "TODO", "speakers" => speakers}
    ]

    with_videos(videos) do |path|
      Yerba::Record.fix_all(Static::Talk.in_file(path), only: [Static::TalkIdValidator, Static::TalkTitleValidator])

      assert_equal ["real-title-testconf-2024", "talk-by-a-b-c-d-and-e-f-testconf-2024"], Static::Talk.in_file(path).map(&:id)
    end
  end

  private

  def title_error(title, **options)
    talk = Static::Talk.new(talk(title, **options))
    talk.valid?

    talk.errors.full_messages_for(:title).first
  end

  def talk(title, kind: nil, speakers: ["Jane Doe"])
    {"title" => title, "kind" => kind, "video_provider" => "not_recorded", "speakers" => speakers}.compact
  end

  def with_videos(videos)
    with_static_data_dir do |root|
      path = File.join(root, "data", "testconf", "testconf-2024", "videos.yml")
      FileUtils.mkdir_p(File.dirname(path))
      Yerba::Document.from(videos).save_to!(path)

      yield path
    end
  end
end
