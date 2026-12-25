# frozen_string_literal: true

require "test_helper"

class Search::Backend::Typesense::FacetCollectionTest < ActiveSupport::TestCase
  test "refresh upserts the current documents and deletes the ones that are gone, without dropping the collection" do
    imported = []
    deleted = []

    documents = Object.new
    documents.define_singleton_method(:import) { |docs, action:| imported << [docs, action] }
    documents.define_singleton_method(:export) { |_options| %w[kind_a kind_gone].map { |id| {id: id}.to_json }.join("\n") }
    documents.define_singleton_method(:[]) { |id| Struct.new(:id) { define_method(:delete) { deleted << id } }.new(id) }

    indexer = Module.new do
      extend Search::Backend::Typesense::FacetCollection

      define_singleton_method(:ensure_collection!) {}
      define_singleton_method(:collection) { Struct.new(:documents).new(documents) }
      define_singleton_method(:facet_documents) { [{id: "kind_a"}, {id: "kind_b"}] }
    end

    indexer.refresh

    assert_equal [[[{id: "kind_a"}, {id: "kind_b"}], "upsert"]], imported
    assert_equal ["kind_gone"], deleted
  end

  test "every facet indexer builds documents with unique ids" do
    [Search::Backend::Typesense::LanguageIndexer, Search::Backend::Typesense::LocationIndexer, Search::Backend::Typesense::KindIndexer].each do |indexer|
      ids = indexer.facet_documents.map { |document| document[:id] }

      assert_equal ids.uniq, ids, "#{indexer.name} has duplicate ids"
    end
  end
end
