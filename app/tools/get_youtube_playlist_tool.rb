# frozen_string_literal: true

class GetYouTubePlaylistTool < ApplicationTool
  annotations open_world_hint: true

  description "Fetch the metadata of a YouTube playlist, like its title, channel and number of videos. Use list_youtube_playlist_videos for its videos."
  parameter :playlist_id, description: "YouTube playlist ID"

  def execute(playlist_id:)
    playlist = Yt::Playlist.new(id: playlist_id)

    {
      title: playlist.title,
      description: playlist.description,
      channel_id: playlist.channel_id,
      channel_title: playlist.channel_title,
      published_at: playlist.published_at&.to_s,
      items_count: playlist.playlist_items.count
    }
  rescue => e
    {error: e.message}
  end
end
