module GitHub
  class AccountsClient < Client
    LOGINS_PER_QUERY = 50

    Account = Data.define(:id, :login, :created_at)

    # Returns a hash of downcased login => Account, or nil when the login doesn't exist.
    # Logins that couldn't be looked up are left out.
    #
    def find_by_logins(logins)
      logins.each_slice(LOGINS_PER_QUERY).reduce({}) { |accounts, batch| accounts.merge(fetch_logins(batch)) }
    end

    def find_by_id(id)
      account = JSON.parse(get("/user/#{id}").body)

      build_account(account["id"], account["login"], account["created_at"])
    rescue NotFound
      nil
    end

    private

    def fetch_logins(logins)
      fields = logins.map.with_index do |login, index|
        <<~GRAPHQL
          account#{index}: repositoryOwner(login: #{login.to_json}) {
            login
            ... on User { databaseId createdAt }
            ... on Organization { databaseId createdAt }
          }
        GRAPHQL
      end

      result = JSON.parse(post("/graphql", body: {query: "{ #{fields.join("\n")} }"}).body)
      raise Error, "GraphQL request failed: #{result["errors"].to_json}" if result["data"].nil?

      failed = Array(result["errors"]).reject { |error| error["type"] == "NOT_FOUND" }
      raise Error, "GraphQL request failed: #{failed.to_json}" if failed.any? { |error| error["path"].blank? }

      failed_keys = failed.map { |error| error["path"].first }

      logins.each_with_index.with_object({}) do |(login, index), accounts|
        key = "account#{index}"
        next if failed_keys.include?(key) || !result["data"].key?(key)

        account = result["data"][key]
        accounts[login.downcase] = account && build_account(account["databaseId"], account["login"], account["createdAt"])
      end
    end

    def build_account(id, login, created_at)
      Account.new(id: id.to_s, login: login, created_at: Time.zone.parse(created_at))
    end
  end
end
