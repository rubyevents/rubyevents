# frozen_string_literal: true

module Api
  module V1
    class GitHubRenamesController < ActionController::API
      def index
        users = User.github_account_renamed.where.not(github_account_renamed_to: nil).order(:id)
        speakers = users.select { |user| Static::Speaker.find_by_github_handle(user.github_handle) }

        render json: {renames: speakers.map { |user| {from: user.github_handle, to: user.github_account_renamed_to} }}
      end
    end
  end
end
