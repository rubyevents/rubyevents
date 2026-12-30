# frozen_string_literal: true

module Api
  module V1
    class SpeakerSocialsController < ActionController::API
      def index
        users = User.verified.not_suspicious.canonical.where.not(id: User.github_account_mismatch).order(:id)
        speakers = users.select { |user| Static::Speaker.find_by_github_handle(user.github_handle) }

        render json: {speakers: speakers.map { |user| socials(user) }}
      end

      private

      def socials(user)
        {
          github: user.github_handle,
          twitter: user.twitter,
          mastodon: user.mastodon,
          bluesky: user.bsky,
          linkedin: user.linkedin,
          website: user.website,
          speakerdeck: user.speakerdeck
        }
      end
    end
  end
end
