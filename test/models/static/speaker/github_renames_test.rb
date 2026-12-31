require "test_helper"

class Static::Speaker::GitHubRenamesTest < ActiveSupport::TestCase
  include StaticSpeakersSandbox

  FakeRecord = Struct.new(:speakers, :saved) do
    def save!
      self.saved = true
    end
  end

  test "updates the handle and the references of a renamed account" do
    record = FakeRecord.new(["Tenderlove", "Yukihiro Matsumoto"], false)
    reference = Yerba::Record::Reference.new(value: "Tenderlove", record: record, selector: "speakers[0]")

    renames = with_references([reference]) { apply("tenderlove", "tenderlove-new") }

    assert_equal "tenderlove-new", Static::Speaker.find_by(name: "Aaron Patterson").github
    assert_includes File.read(@sandboxed_speakers_file.path), %(github: "tenderlove-new")
    assert_equal ["tenderlove-new", "Yukihiro Matsumoto"], record.speakers
    assert record.saved
    assert_includes renames.report, "`tenderlove` is now [`tenderlove-new`](https://github.com/tenderlove-new)"
  end

  test "ignores handles that aren't in the file" do
    assert_unchanged do
      renames = apply("not-a-speaker-handle", "new-handle")

      assert_empty renames.applied
      assert_empty renames.skipped
    end
  end

  test "leaves out handles on the ignore list" do
    assert_unchanged do
      renames = Static::Speaker::GitHubRenames.new([{"from" => "Tenderlove", "to" => "tenderlove-new"}], ignored: ["tenderlove"]).apply!

      assert_empty renames.applied
      assert_not_includes renames.report, "tenderlove"
    end
  end

  test "skips a handle another speaker already uses" do
    assert_unchanged do
      assert_match(/another speaker already uses/, apply("tenderlove", "matz").skipped.sole.reason)
    end
  end

  test "skips a handle that isn't supported" do
    assert_unchanged do
      assert_match(/isn't a supported handle/, apply("tenderlove", "tenderlove_company").skipped.sole.reason)
    end
  end

  test "takes over the name on the GitHub profile and keeps the previous one as an alias" do
    renames = apply("tenderlove", "tenderlove-new", name: " Aaron  Love ")
    speaker = Static::Speaker.find_by_github_handle("tenderlove-new")

    assert_equal ["Aaron Love", "aaron-love"], [speaker.name, speaker.slug]
    assert_includes speaker["aliases"], {"name" => "Aaron Patterson", "slug" => "aaron-patterson"}
    assert_includes renames.report, "- Aaron Patterson: `tenderlove` is now [`tenderlove-new`](https://github.com/tenderlove-new), name changed to **Aaron Love**"
    assert_empty Static::Speaker.missing_speakers
  end

  test "keeps the name when the profile has the same one or none" do
    ["tenderlove", "tenderlove-0", "tenderlove-1", "tenderlove-2"].each_cons(2).zip([nil, "", "aaron patterson"]) do |(from, to), name|
      rename = apply(from, to, name: name).applied.sole

      assert_equal [nil, nil], [rename.name, rename.note]
    end
  end

  test "keeps the name when the profile doesn't show a full name" do
    names = ["Aaron", "Aaron Love 🚀", "Aaron @ Love"]

    ["tenderlove", "tenderlove-0", "tenderlove-1", "tenderlove-2"].each_cons(2).zip(names) do |(from, to), name|
      renames = apply(from, to, name: name)

      assert_nil renames.applied.sole.name
      assert_includes renames.report, "the profile says `#{name}`, which doesn't look like a full name"
    end
  end

  test "keeps the name when another speaker already uses the new one" do
    renames = apply("tenderlove", "tenderlove-new", name: "Yukihiro Matsumoto")

    assert_equal "Aaron Patterson", Static::Speaker.find_by_github_handle("tenderlove-new").name
    assert_includes renames.report, "which another speaker already uses"
  end

  private

  def apply(from, to, name: nil)
    Static::Speaker::GitHubRenames.new([{"from" => from, "to" => to}], profile_name: ->(_login) { name }).apply!
  end

  def assert_unchanged(&block)
    assert_no_changes(-> { File.read(@sandboxed_speakers_file.path) }, &block)
  end

  def with_references(references)
    Static::Speaker.define_singleton_method(:inbound_references) { references }
    yield
  ensure
    Static::Speaker.singleton_class.remove_method(:inbound_references)
  end
end
