# frozen_string_literal: true

class ListYouTubePlaylistVideosTool < ApplicationTool
  include FormatsYouTubeVideos

  annotations open_world_hint: true

  description "List the videos of a YouTube playlist with their metadata, in playlist order."
  parameter :playlist_id, description: "YouTube playlist ID"
  paginated default: 25

  def execute(playlist_id:, limit: 25, offset: 0)
    items = Yt::Playlist.new(id: playlist_id).playlist_items

    paginate(:videos, items, limit: limit, offset: offset) { |item| fetch_video(item.snippet.resource_id.try(:[], "videoId")) }
  rescue => e
    {error: e.message}
  end

  private

  def fetch_video(id)
    video_to_hash(Yt::Video.new(id: id))
  rescue => e
    {id: id, error: e.message}
  end
end
