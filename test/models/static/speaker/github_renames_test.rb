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

  private

  def apply(from, to)
    Static::Speaker::GitHubRenames.new([{"from" => from, "to" => to}]).apply!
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
