# frozen_string_literal: true

require_relative "boot"

require "rails"
require "action_controller/railtie" rescue LoadError
require "action_view/railtie" rescue LoadError
require "action_mailer/railtie" rescue LoadError
require "active_job/railtie" rescue LoadError
require "action_cable/engine" rescue LoadError
require "rails/test_unit/railtie" rescue LoadError

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Aldwin7894
  class Application < Rails::Application
    # Use the responders controller from the responders gem
    config.app_generators.scaffold_controller :responders_controller

    # get env variables from credentials
    config.before_configuration do
      Rails.application.credentials.config.each do |key, value|
        allowlist = %w(
          ANILIST_USER_ID
          ASSETS_BASE_URL
          CF_TURNSTILE_SITE_KEY
          DATABASE_URL
          DISCORD_APP_ID
          DISCORD_USER_ID
          FANART_BASE_URL
          LASTFM_USERNAME
          LISTENBRAINZ_USERNAME
          RAILS_HOST
          RAILS_MAX_THREADS
          RAILS_MIN_THREADS
          REDIS_URL
        )
        next unless allowlist.include?(key.to_s)

        ENV.store(key.to_s, value.to_s)
      end
    end

    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 7.0
    config.time_zone = "Singapore"
    config.x.feature.lograge = Rails.application.credentials.config.dig(:LOGRAGE) == "true"
    config.middleware.use Mongo::QueryCache::Middleware
    config.middleware.use Rack::Deflater
    config.middleware.use Rack::Brotli
    config.action_controller.forgery_protection_origin_check = false
    config.session_store :cookie_store, key: "_app_session"
    config.action_view.form_with_generates_remote_forms = false
    config.autoload_paths += %W(#{config.root}/lib/discord_bot)
    config.eager_load_paths += %W(#{config.root}/lib/discord_bot)
    config.action_dispatch.default_headers.merge!({
      "Cross-Origin-Resource-Policy" => "cross-origin",
      "Cross-Origin-Embedder-Policy-Report-Only" => "require-corp",
      "Cross-Origin-Opener-Policy" => "same-origin"
    })

    config.generators do |g|
      g.orm :mongoid
    end

    config.exceptions_app = self.routes
    config.autoload_lib(ignore: %w[asset tasks discord_bot])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
