require "test_helper"

class GitHub::ContributorsClientTest < ActiveSupport::TestCase
  test "looks up users in batches of USERS_PER_QUERY" do
    contributors = 120.times.map do |i|
      {login: "user#{i}", avatar_url: "https://avatars.example/#{i}", html_url: "https://github.com/user#{i}"}
    end

    graphql_requests = 0

    VCR.turned_off do
      stub_request(:get, "https://api.github.com/repos/rubyevents/rubyevents/contributors")
        .with(query: hash_including("page" => "1"))
        .to_return(status: 200, body: (contributors + [{login: "dependabot[bot]"}]).to_json, headers: {"Content-Type" => "application/json"})

      stub_request(:get, "https://api.github.com/repos/rubyevents/rubyevents/contributors")
        .with(query: hash_including("page" => "2"))
        .to_return(status: 200, body: "[]", headers: {"Content-Type" => "application/json"})

      stub_request(:post, "https://api.github.com/graphql").to_return do |request|
        graphql_requests += 1
        logins = JSON.parse(request.body)["query"].scan(/login: "([^"]+)"/).flatten
        data = logins.each_with_index.to_h { |login, i| ["user#{i}", {login: login, name: login.upcase, avatarUrl: nil, url: nil}] }

        {status: 200, body: {data: data}.to_json, headers: {"Content-Type" => "application/json"}}
      end

      result = GitHub::ContributorsClient.new.fetch_all

      assert_equal 3, graphql_requests
      assert_equal 120, result.size
      assert_equal({login: "user119", name: "USER119", avatar_url: "https://avatars.example/119", html_url: "https://github.com/user119"}, result.last)
    end
  end
end
