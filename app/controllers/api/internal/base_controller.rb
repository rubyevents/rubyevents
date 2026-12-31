# frozen_string_literal: true

module Api
  module Internal
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods

      before_action :authenticate_api_key

      private

      def authenticate_api_key
        authenticate_or_request_with_http_token do |token|
          api_key = ENV["INTERNAL_API_KEY"]

          api_key.present? && ActiveSupport::SecurityUtils.secure_compare(token, api_key)
        end
      end
    end
  end
end
