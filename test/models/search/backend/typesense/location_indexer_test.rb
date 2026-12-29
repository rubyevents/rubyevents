# frozen_string_literal: true

require "test_helper"

class Search::Backend::Typesense::LocationIndexerTest < ActiveSupport::TestCase
  test "location indexer class exists" do
    assert defined?(Search::Backend::Typesense::LocationIndexer)
  end

  test "collection_schema returns valid schema" do
    schema = Search::Backend::Typesense::LocationIndexer.collection_schema

    assert_equal "locations", schema["name"]
    assert_kind_of Array, schema["fields"]
    assert schema["fields"].any? { |f| f["name"] == "name" }
    assert schema["fields"].any? { |f| f["name"] == "type" }
    assert schema["fields"].any? { |f| f["name"] == "event_count" }
  end

  test "responds to reindex_all" do
    assert Search::Backend::Typesense::LocationIndexer.respond_to?(:reindex_all)
  end

  test "responds to index_continents" do
    assert Search::Backend::Typesense::LocationIndexer.respond_to?(:index_continents)
  end

  test "responds to index_countries" do
    assert Search::Backend::Typesense::LocationIndexer.respond_to?(:index_countries)
  end

  test "responds to index_states" do
    assert Search::Backend::Typesense::LocationIndexer.respond_to?(:index_states)
  end

  test "responds to index_cities" do
    assert Search::Backend::Typesense::LocationIndexer.respond_to?(:index_cities)
  end

  test "responds to search" do
    assert Search::Backend::Typesense::LocationIndexer.respond_to?(:search)
  end

  test "build_continent_documents returns array" do
    documents = Search::Backend::Typesense::LocationIndexer.send(:build_continent_documents)

    assert_kind_of Array, documents
  end

  test "build_country_documents returns array" do
    documents = Search::Backend::Typesense::LocationIndexer.send(:build_country_documents)

    assert_kind_of Array, documents
  end

  test "build_state_documents returns array" do
    documents = Search::Backend::Typesense::LocationIndexer.send(:build_state_documents)

    assert_kind_of Array, documents
  end

  test "build_city_documents returns array" do
    documents = Search::Backend::Typesense::LocationIndexer.send(:build_city_documents)

    assert_kind_of Array, documents
  end

  test "city documents count the same events and users as the city itself, with a fixed number of queries" do
    now = Time.current
    City.insert_all!([
      {name: "Groupville", slug: "groupville", country_code: "HU", state_code: nil, latitude: 1, longitude: 2, created_at: now, updated_at: now},
      {name: "Groupville", slug: "groupville-tx", country_code: "US", state_code: "TX", latitude: 3, longitude: 4, created_at: now, updated_at: now}
    ])
    events(:rails_world_2023).update_columns(city: "Groupville", country_code: "HU", state_code: nil, ruby_focused: true)
    users(:one).update_columns(city: "Groupville", country_code: "US", state_code: "TX", latitude: 3, longitude: 4, talks_count: 1)

    documents = nil
    assert_queries_count(3) { documents = Search::Backend::Typesense::LocationIndexer.send(:build_city_documents) }

    counts = documents.to_h { |document| [document[:slug], [document[:event_count], document[:user_count]]] }

    assert_equal [1, 0], counts["groupville"]
    assert_equal [0, 1], counts["groupville-tx"]
    assert_equal City.all.to_h { |city| [city.slug, [city.events_count, city.users_count]] }, counts
  end

  test "state documents use the coordinates of the state's first geocoded event" do
    events(:rails_world_2023).update_columns(country_code: "US", state_code: "TX", latitude: 30.5, longitude: -97.5)
    first = Event.geocoded.where(country_code: "US", state_code: "TX").first

    Search::Backend::Typesense::LocationIndexer.facet_documents
    document = Search::Backend::Typesense::LocationIndexer.send(:build_state_documents).find { |state| state[:id] == "state_US_TX" }

    assert_equal [first.latitude.to_f, first.longitude.to_f], document[:coordinates]
  end
end
