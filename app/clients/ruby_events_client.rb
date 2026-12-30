class RubyEventsClient < ApplicationClient
  BASE_URI = "https://www.rubyevents.org"

  def github_renames
    JSON.parse(get("/api/internal/github_renames").body).fetch("renames")
  end

  def speaker_socials
    JSON.parse(get("/api/internal/speaker_socials").body).fetch("speakers")
  end

  private

  def token
    @token || ENV["INTERNAL_API_KEY"].presence
  end
end
