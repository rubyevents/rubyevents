# frozen_string_literal: true

require "test_helper"

class Search::Backend::Typesense::IndexerTest < ActiveSupport::TestCase
  test "indexer class exists" do
    assert defined?(Search::Backend::Typesense::Indexer)
  end

  test "indexer responds to index" do
    assert Search::Backend::Typesense::Indexer.respond_to?(:index)
  end

  test "indexer responds to remove" do
    assert Search::Backend::Typesense::Indexer.respond_to?(:remove)
  end

  test "indexer responds to reindex_all" do
    assert Search::Backend::Typesense::Indexer.respond_to?(:reindex_all)
  end

  test "indexer responds to reindex_talks" do
    assert Search::Backend::Typesense::Indexer.respond_to?(:reindex_talks)
  end

  test "indexer responds to reindex_users" do
    assert Search::Backend::Typesense::Indexer.respond_to?(:reindex_users)
  end

  test "indexer responds to reindex_events" do
    assert Search::Backend::Typesense::Indexer.respond_to?(:reindex_events)
  end

  test "indexer responds to reindex_topics" do
    assert Search::Backend::Typesense::Indexer.respond_to?(:reindex_topics)
  end

  test "indexer responds to reindex_series" do
    assert Search::Backend::Typesense::Indexer.respond_to?(:reindex_series)
  end

  test "indexer responds to reindex_organizations" do
    assert Search::Backend::Typesense::Indexer.respond_to?(:reindex_organizations)
  end

  test "remove_deleted removes documents whose record is gone, along with a talk's transcript passages" do
    talk = talks(:one)
    deletions = []
    removed_passages = nil

    documents = Object.new
    documents.define_singleton_method(:export) { |_options| [talk.id, 999_999_999].map { |id| {id: id.to_s}.to_json }.join("\n") }
    documents.define_singleton_method(:delete) { |options| deletions << options }

    missing = Object.new
    missing.define_singleton_method(:export) { |_options| raise ::Typesense::Error::ObjectNotFound.new(response: nil) }

    collections = Hash.new(Struct.new(:documents).new(missing))
    collections[Talk.typesense_collection_name] = Struct.new(:documents).new(documents)

    ::Typesense.stub(:client, Struct.new(:collections).new(collections)) do
      Search::Backend::Typesense::TranscriptPassageIndexer.stub(:remove_talks, ->(ids) { removed_passages = ids }) do
        Search::Backend::Typesense::Indexer.remove_deleted
      end
    end

    assert_equal [{filter_by: "id:[999999999]"}], deletions
    assert_equal ["999999999"], removed_passages
  end
end
