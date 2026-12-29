# frozen_string_literal: true

require "test_helper"

class Search::BackendTest < ActiveSupport::TestCase
  test "resolve returns SQLiteFTS by default in test environment" do
    assert_equal Search::Backend::SQLiteFTS, Search::Backend.resolve
  end

  test "resolve returns SQLiteFTS when preferred is sqlite_fts" do
    assert_equal Search::Backend::SQLiteFTS, Search::Backend.resolve(:sqlite_fts)
  end

  test "resolve returns SQLiteFTS when preferred is sqlite_fts string" do
    assert_equal Search::Backend::SQLiteFTS, Search::Backend.resolve("sqlite_fts")
  end

  test "resolve returns default backend for unknown preference" do
    assert_equal Search::Backend::SQLiteFTS, Search::Backend.resolve(:unknown)
  end

  test "backends hash contains both backends" do
    assert_equal Search::Backend::SQLiteFTS, Search::Backend.backends[:sqlite_fts]
  end

  test "index does not raise for valid record" do
    record = talks(:one)

    assert_nothing_raised do
      Search::Backend.index(record)
    end
  end

  test "remove does not raise for valid record" do
    record = talks(:one)

    assert_nothing_raised do
      Search::Backend.remove(record)
    end
  end

  test "reindex_changed_since indexes everything the skipped callbacks would have" do
    talk = talks(:one)
    organization = organizations(:one)
    renamed = users(:two)
    started_at = 1.minute.from_now

    travel_to 2.minutes.from_now do
      Search::Backend.without_indexing do
        talk.touch
        organization.touch
        renamed.aliases.create!(name: "Another Name", slug: "another-name")
      end
    end

    indexed = []
    Search::Backend.stub(:index_all, ->(records) { indexed.concat(records) }) do
      Search::Backend.reindex_changed_since(started_at)
    end

    assert_includes indexed, talk
    assert_includes indexed, talk.user_talks.first.user
    assert_includes indexed, talk.event
    assert_includes indexed, organization
    assert_includes indexed, renamed
    assert_not_includes indexed, talks(:two)
  end

  test "reindex_changed_since indexes the talks of a changed event" do
    talk = talks(:one)
    started_at = 1.minute.from_now

    travel_to(2.minutes.from_now) { talk.event.touch }

    indexed = []
    Search::Backend.stub(:index_all, ->(records) { indexed.concat(records) }) do
      Search::Backend.reindex_changed_since(started_at)
    end

    assert_includes indexed, talk
  end

  test "index_all falls back to indexing one by one when a batch fails" do
    indexed = []
    broken = talks(:two)
    indexer = Object.new
    indexer.define_singleton_method(:index_all) { |_records| raise "batch failed" }
    indexer.define_singleton_method(:index) { |record| (record == broken) ? raise("bad record") : indexed << record }
    backend = Struct.new(:indexer, :name) { def available? = true }.new(indexer, "Fake")

    Search::Backend.stub(:backends, {fake: backend}) do
      Search::Backend.index_all([talks(:one), broken, users(:one)])
    end

    assert_equal [talks(:one), users(:one)], indexed
  end

  test "index_all does nothing while indexing is skipped" do
    Search::Backend.stub(:backends, -> { flunk "should not index" }) do
      Search::Backend.without_indexing { Search::Backend.index_all([talks(:one)]) }
    end
  end

  test "reindex_changed_since removes deleted documents only for models that lost records" do
    started_at = Time.current
    counts_before = Search::Backend.record_counts
    calls = []
    indexer = Object.new
    indexer.define_singleton_method(:index_all) { |_records| }
    indexer.define_singleton_method(:remove_deleted) { |models| calls << [:remove_deleted, models] }
    indexer.define_singleton_method(:refresh_facets) { calls << [:refresh_facets] }
    backend = Struct.new(:indexer, :name) { def available? = true }.new(indexer, "Fake")

    Search::Backend.stub(:backends, {fake: backend}) do
      Search::Backend.reindex_changed_since(started_at, counts_before: counts_before)
      assert_equal [[:refresh_facets]], calls

      calls.clear
      travel_to(1.minute.from_now) { Topic.create!(name: "Brand New Topic") }
      Search::Backend.reindex_changed_since(started_at, counts_before: counts_before)
      assert_equal [[:refresh_facets]], calls

      calls.clear
      organizations(:one).destroy!
      Search::Backend.reindex_changed_since(started_at, counts_before: counts_before)
      assert_equal [[:remove_deleted, [Organization]], [:refresh_facets]], calls
    end
  end

  test "reindex_changed_since checks every model for deleted documents without counts from before" do
    removed = nil
    indexer = Object.new
    indexer.define_singleton_method(:remove_deleted) { |models| removed = models }
    backend = Struct.new(:indexer, :name) { def available? = true }.new(indexer, "Fake")

    Search::Backend.stub(:backends, {fake: backend}) do
      Search::Backend.reindex_changed_since(Time.current)
    end

    assert_equal Search::Backend.indexed_models, removed
  end
end
