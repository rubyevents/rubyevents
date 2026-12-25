# frozen_string_literal: true

class ListYouTubeChannelVideosTool < ApplicationTool
  include FormatsYouTubeVideos

  annotations open_world_hint: true

  description "List the most recent videos of a YouTube channel with their metadata. Useful for finding new conference uploads."
  parameter :channel_id, description: "YouTube channel ID (starts with UC...)"
  parameter :limit, description: "Maximum number of videos to return (default: 25)", type: "integer", required: false

  def execute(channel_id:, limit: 25)
    channel = Yt::Channel.new(id: channel_id)

    videos = channel.videos.take(limit.to_i).map do |video|
      video_to_hash(video)
    end

    {
      channel_id: channel.id,
      channel_title: channel.title,
      video_count: videos.size,
      videos: videos
    }
  rescue => e
    {error: e.message}
  end
end
