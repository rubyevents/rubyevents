require "test_helper"

class GitHub::AccountsClientTest < ActiveSupport::TestCase
  setup do
    @client = GitHub::AccountsClient.new
  end

  test "finds accounts by login and returns nil for logins that don't exist" do
    stub_graphql(data: {
      account0: {login: "Octocat", databaseId: 1, createdAt: "2011-01-25T18:44:36Z"},
      account1: nil
    }, errors: [{type: "NOT_FOUND", path: ["account1"]}])

    accounts = @client.find_by_logins(["octocat", "gone"])

    assert_equal "1", accounts["octocat"].id
    assert accounts.key?("gone")
    assert_nil accounts["gone"]
  end

  test "leaves out logins that failed for another reason" do
    stub_graphql(data: {account0: nil}, errors: [{type: "SERVICE_UNAVAILABLE", path: ["account0"]}])

    assert_empty @client.find_by_logins(["octocat"])
  end

  test "raises when the whole request failed" do
    stub_graphql(errors: [{type: "RATE_LIMITED"}])

    assert_raises(ApplicationClient::Error) { @client.find_by_logins(["octocat"]) }
  end

  test "looks up logins in batches" do
    request = stub_graphql(data: {})

    @client.find_by_logins((1..51).map { |index| "user#{index}" })

    assert_requested request, times: 2
  end

  test "finds an account by id" do
    stub_request(:get, "https://api.github.com/user/1")
      .to_return(status: 200, body: {id: 1, login: "octocat", created_at: "2011-01-25T18:44:36Z"}.to_json)
    stub_request(:get, "https://api.github.com/user/2").to_return(status: 404, body: "{}")

    assert_equal "octocat", @client.find_by_id(1).login
    assert_nil @client.find_by_id(2)
  end

  private

  def stub_graphql(body)
    stub_request(:post, "https://api.github.com/graphql").to_return(status: 200, body: body.to_json)
  end
end
