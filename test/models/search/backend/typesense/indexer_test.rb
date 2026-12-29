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

  test "index_all imports each model's records in one request, deletes hidden ones and logs rejected documents" do
    requests = []
    collections = Hash.new do |hash, name|
      documents = Object.new
      documents.define_singleton_method(:import) do |docs, action:|
        requests << [name, :import, docs.map { |doc| doc["id"] }]
        docs.map.with_index { |_, index| (index == 1) ? {"success" => false, "error" => "bad field"} : {"success" => true} }
      end
      documents.define_singleton_method(:delete) { |options| requests << [name, :delete, options[:filter_by]] }
      hash[name] = Struct.new(:documents).new(documents)
    end

    talks = [talks(:one), talks(:two)]
    speaker = users(:one)
    hidden = users(:two)
    speaker.define_singleton_method(:should_index?) { true }
    hidden.define_singleton_method(:should_index?) { false }
    errors = []
    with_passages = []

    ::Typesense.stub(:client, Struct.new(:collections).new(collections)) do
      Talk.stub(:typesense_ensure_init, {alias_name: "Talk"}) do
        User.stub(:typesense_ensure_init, {alias_name: "User"}) do
          Search::Backend::Typesense::TranscriptPassageIndexer.stub(:index_talks, ->(records) { with_passages.concat(records) }) do
            Rails.logger.stub(:error, ->(message) { errors << message }) do
              Search::Backend::Typesense::Indexer.index_all([*talks, speaker, hidden])
            end
          end
        end
      end
    end

    assert_equal [
      ["Talk", :import, talks.map { |talk| talk.id.to_s }],
      ["User", :import, [speaker.id.to_s]],
      ["User", :delete, "id:[#{hidden.id}]"]
    ], requests
    assert_equal ["Typesense: Failed to index Talk##{talks.second.id}: bad field"], errors
    assert_equal [talks(:one)], with_passages
  end

  test "index_all replaces the passages of all talks with transcripts at once" do
    talk = talks(:one)
    other = talks(:two)
    [talk, other].each { |record| Talk::Transcript.where(talk: record).first || Talk::Transcript.create!(talk: record, language: "en") }
    batches = []

    Search::Backend::Typesense::Indexer.stub(:import, nil) do
      Search::Backend::Typesense::TranscriptPassageIndexer.stub(:index_talks, ->(records) { batches << records }) do
        Search::Backend::Typesense::Indexer.index_all([talk, other])
      end
    end

    assert_equal [[talk, other]], batches
  end
end
