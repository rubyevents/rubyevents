# frozen_string_literal: true

module FormatsYouTubeVideos
  private

  def video_to_hash(video)
    {
      id: video.id,
      title: video.title,
      description: video.description,
      published_at: video.published_at&.to_s,
      channel_id: video.channel_id,
      channel_title: video.channel_title,
      thumbnails: video.thumbnail_url,
      length: video.length,
      duration: video.duration,
      tags: video.tags
    }
  end
end
