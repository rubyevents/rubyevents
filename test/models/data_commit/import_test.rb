require "test_helper"

class DataCommit::ImportTest < ActiveSupport::TestCase
  test "imports commits with their changes" do
    assert_equal 1, import(entry("a", changes: [["Static::Talk", "talk-a", "updated", "video_provider", "scheduled", "youtube"]], subject: "Publish (#12)"))

    change = DataChange.sole

    assert_predicate change, :updated?
    assert_equal ["Static::Talk", "talk-a", "video_provider", "scheduled", "youtube"], [change.record_type, change.current_key, change.field, change.previous_value, change.new_value]
    assert_equal 12, change.pr_number
    assert_equal Time.utc(2026, 1, 1), change.committed_at
  end

  test "keeps lists and hashes as values" do
    import(entry("a", changes: [["Static::Talk", "talk-a", "updated", "speakers", nil, ["Ann", {"name" => "Bob"}]]]))

    assert_nil DataChange.sole.previous_value
    assert_equal ["Ann", {"name" => "Bob"}], DataChange.sole.new_value
  end

  test "skips commits it already has" do
    import(entry("a"))

    assert_equal 1, import(entry("a"), entry("b"))
    assert_equal %w[a b], DataCommit.order(:id).pluck(:sha)
    assert_equal 2, DataChange.count
  end

  test "the first import is history and later commits are live" do
    import(entry("a", date: 1.day.ago))
    assert_empty DataCommit.live

    travel 1.hour
    import(entry("a", date: 1.day.ago), entry("b", date: 5.minutes.ago))

    assert_equal ["b"], DataCommit.live.pluck(:sha)
    assert_equal 1, DataChange.live.count
  end

  test "continues a first import that stopped halfway without making old commits live" do
    broken = entry("b", date: 1.day.ago, changes: [["Static::Talk", nil, "added", nil, nil, nil]])
    assert_raises(ActiveRecord::NotNullViolation) { import(entry("a", date: 2.days.ago), broken) }
    assert_equal ["a"], DataCommit.pluck(:sha)

    travel 1.hour
    import(entry("a", date: 2.days.ago), entry("b", date: 1.day.ago))

    assert_equal %w[a b], DataCommit.order(:id).pluck(:sha)
    assert_empty DataCommit.live
  end

  test "earlier changes follow a rename" do
    import(
      entry("a", changes: [added("one"), added("two")]),
      entry("b", changes: [renamed("one", "two"), renamed("two", "three")])
    )

    assert_equal [%w[one added], %w[two renamed]], keys_and_actions("two")
    assert_equal [%w[two added], %w[three renamed]], keys_and_actions("three")
    assert_empty keys_and_actions("one")
  end

  test "talks and events find their changes" do
    talk = talks(:one)
    import(entry("a", changes: [added(talk.static_id), ["Static::Event", talk.event.slug, "added", nil, nil, nil], ["Static::Venue", talk.event.slug, "added", nil, nil, nil]]))

    assert_equal ["Static::Talk"], talk.data_changes.map(&:record_type)
    assert_equal ["Static::Event"], talk.event.data_changes.map(&:record_type)
  end

  test "rejects changes of another version" do
    assert_raises(ArgumentError) { import(version: 0) }
  end

  test "rejects changes that were cut off" do
    file = gzip([{version: Yerba::Record::Changes::VERSION}, entry("a")])

    assert_raises(Zlib::Error) { DataCommit::Import.new(StringIO.new(file[0...-12])).run }
  end

  private

  def import(*entries, version: Yerba::Record::Changes::VERSION)
    DataCommit::Import.new(StringIO.new(gzip([{version: version}, *entries]))).run
  end

  def gzip(lines)
    ActiveSupport::Gzip.compress(lines.map { |line| "#{line.to_json}\n" }.join)
  end

  def entry(sha, date: Time.utc(2026, 1, 1), subject: "Commit #{sha}", changes: [added("talk-#{sha}")])
    {sha: sha, author: "Test", date: date.utc.iso8601, subject: subject, changes: changes}
  end

  def added(key)
    ["Static::Talk", key, "added", nil, nil, nil]
  end

  def renamed(from, to)
    ["Static::Talk", to, "renamed", nil, from, to]
  end

  def keys_and_actions(key)
    DataChange.for_record(Static::Talk, key).chronological.pluck(:record_key, :action)
  end
end
