module Router
  class << self
    include Rails.application.routes.url_helpers

    def asset_path(...)
      ActionController::Base.helpers.asset_path(...)
    end

    def image_path(...)
      ActionController::Base.helpers.image_path(...)
    end

    def image_url(path, **options)
      url_options = Rails.application.routes.default_url_options.merge(options)
      ActionDispatch::Http::URL.url_for(url_options.merge(path: image_path(path)))
    end
  end
end
