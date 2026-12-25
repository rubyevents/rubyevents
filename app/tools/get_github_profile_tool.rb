# frozen_string_literal: true

class GetGitHubProfileTool < ApplicationTool
  annotations open_world_hint: true

  description "Fetch a GitHub user's public profile by username."
  parameter :username, description: "GitHub username/handle (without @)"

  def execute(username:)
    handle = username.delete_prefix("@")
    profile = client.profile(handle)

    return {error: "User not found"} unless profile

    profile.to_h
  rescue => e
    {error: e.message}
  end

  private

  def client
    @client ||= GitHub::UserClient.new
  end
end
