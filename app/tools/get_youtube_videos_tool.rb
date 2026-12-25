# frozen_string_literal: true

class GetYouTubeVideosTool < ApplicationTool
  include FormatsYouTubeVideos

  annotations open_world_hint: true

  description "Fetch YouTube metadata (title, description, dates, length, channel) for one or more videos by their IDs."
  parameter :video_ids, description: "YouTube video IDs, up to 50 (e.g., ['dQw4w9WgXcQ'])", type: "array"

  def execute(video_ids:)
    return {error: "Pass at least one video ID"} if video_ids.empty?
    return {error: "Pass at most 50 video IDs, got #{video_ids.size}"} if video_ids.size > 50

    Yt::Collections::Videos.new.where(id: video_ids.join(",")).map { |video| video_to_hash(video) }
  rescue => e
    {error: e.message}
  end
end
