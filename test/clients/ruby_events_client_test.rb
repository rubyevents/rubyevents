require "test_helper"

class RubyEventsClientTest < ActiveSupport::TestCase
  setup do
    @original_api_key = ENV["INTERNAL_API_KEY"]
    ENV["INTERNAL_API_KEY"] = "test-key"
  end

  teardown do
    ENV["INTERNAL_API_KEY"] = @original_api_key
  end

  test "sends the API key when fetching renames" do
    request = stub_request(:get, "https://www.rubyevents.org/api/internal/github_renames")
      .with(headers: {"Authorization" => "Bearer test-key"})
      .to_return(body: {renames: [{from: "old", to: "new"}]}.to_json)

    assert_equal [{"from" => "old", "to" => "new"}], RubyEventsClient.new.github_renames
    assert_requested request
  end

  test "sends the API key when fetching socials" do
    request = stub_request(:get, "https://www.rubyevents.org/api/internal/speaker_socials")
      .with(headers: {"Authorization" => "Bearer test-key"})
      .to_return(body: {speakers: []}.to_json)

    assert_empty RubyEventsClient.new.speaker_socials
    assert_requested request
  end
end
