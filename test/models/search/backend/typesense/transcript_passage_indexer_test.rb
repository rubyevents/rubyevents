# frozen_string_literal: true

require "test_helper"

class Search::Backend::Typesense::TranscriptPassageIndexerTest < ActiveSupport::TestCase
  class FakeCollection
    attr_reader :calls

    def initialize(fields)
      @fields = fields
      @calls = []
    end

    def retrieve = {"fields" => @fields.map { |name| {"name" => name} }}

    def documents = self

    def delete(options = :collection)
      @calls << [:delete, options]
    end

    def import(documents, _options)
      @calls << [:import, documents.map { |document| document[:talk_id] }.uniq]
    end
  end

  setup do
    @indexer = Search::Backend::Typesense::TranscriptPassageIndexer
    @fields = @indexer.collection_schema["fields"].map { |field| field["name"] }

    @talk = Talk.watchable.first
    @talk.talk_transcripts.destroy_all
    cue = Talk::Transcript::Cue.new(start_time: "00:00:01.000", end_time: "00:00:05.000", text: "Hello world")
    @talk.talk_transcripts.create!(language: "en", raw_transcript: Talk::Transcript::CueList.new(cues: [cue]))
  end

  test "reindex_all replaces a talk's passages without dropping the collection" do
    collection = FakeCollection.new(@fields)

    @indexer.stub(:collection, collection) { @indexer.reindex_all }

    assert_not_includes collection.calls, [:delete, :collection]
    assert_equal :delete, collection.calls.first.first
    assert_includes collection.calls.first.last[:filter_by], @talk.id.to_s
    assert collection.calls.any? { |call, ids| call == :import && ids.include?(@talk.id.to_s) }
  end

  test "reindex_all removes the passages of talks that aren't watchable anymore" do
    unwatchable = talks(:two)
    unwatchable.update_column(:video_provider, "scheduled")
    collection = FakeCollection.new(@fields)

    @indexer.stub(:collection, collection) { @indexer.reindex_all }

    assert_match(/\b#{unwatchable.id}\b/, collection.calls.last.last[:filter_by])
  end

  test "reindex_all recreates the collection when its schema changed" do
    collection = FakeCollection.new(@fields - ["language"])

    @indexer.stub(:collection, collection) { @indexer.reindex_all }

    assert_equal [:delete, :collection], collection.calls.first
  end
end
