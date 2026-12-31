require "test_helper"

class Search::Backend::Typesense::AliasSynonymsTest < ActiveSupport::TestCase
  test "Talk sends aliases created after boot to Typesense as one-way synonyms" do
    assert_alias_synonyms_sent_for Talk
  end

  test "User sends aliases created after boot to Typesense as one-way synonyms" do
    assert_alias_synonyms_sent_for User
  end

  private

  def assert_alias_synonyms_sent_for(model)
    user = User.create!(name: "Synonym Speaker")
    user.aliases.create!(name: "Synonym Nickname", slug: "synonym-nickname")

    stub_request(:post, %r{/collections\z}).to_return(status: 201, body: "{}", headers: {"Content-Type" => "application/json"})
    stub_request(:put, %r{/synonyms/}).to_return(status: 200, body: "{}", headers: {"Content-Type" => "application/json"})

    model.create_collection("test_collection", model.typesense_settings)

    assert_requested :put, %r{/collections/test_collection/synonyms/synonym-speaker-synonym\z},
      body: {root: "synonym-speaker", synonyms: ["synonym-nickname"]}.to_json
  end
end
