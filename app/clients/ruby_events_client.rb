class RubyEventsClient < ApplicationClient
  BASE_URI = "https://www.rubyevents.org"

  def github_renames
    JSON.parse(get("/api/v1/github_renames").body).fetch("renames")
  end

  def speaker_socials
    JSON.parse(get("/api/v1/speaker_socials").body).fetch("speakers")
  end
end
