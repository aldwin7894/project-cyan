# frozen_string_literal: true
# typed: true

require "discord_api"

class DiscordBannerController < ActionController::API
  include AbstractController::Callbacks
  include ActionController::ConditionalGet
  include ActionController::ContentSecurityPolicy
  include ActionController::Helpers
  include ActionController::MimeResponds
  include ActionView::Layouts
  include DiscordHelper

  helper ApplicationHelper
  layout "discord-banner"

  if Rails.env.development?
    content_security_policy false
  else
    content_security_policy false, unless: :svg_request?
    content_security_policy only: :index, if: :svg_request? do |policy|
      policy.directives.clear
      policy.default_src :none
      policy.img_src :none
      policy.style_src :unsafe_inline
      policy.script_src :none
    end
  end

  # FERRUM_OPTIONS = {
  #   window_size: [600, 126],
  #   browser_path: "/usr/bin/microsoft-edge-beta",
  #   browser_options: {
  #     'no-sandbox': nil,
  #     'no-first-run': nil
  #   },
  #   timeout: 60,
  #   pending_connection_errors: false
  # }

  def index
    generate_content(params)
  rescue StandardError => _e
    @large_image = nil
    @icon = nil
  ensure
    if @activity[:name].blank?
      expires_now
      respond_to do |format|
        format.html do
          render layout: true
        end
        format.svg do
          response.set_header("Cross-Origin-Resource-Policy", "cross-origin")
          render layout: false
        end
      end
    elsif stale?(etag: [@activity, @background, @foreground, @bottom_line, @display_username],
      public: true)
      respond_to do |format|
        # format.png do
        #   browser = Ferrum::Browser.new(**FERRUM_OPTIONS)
        #   browser.go_to("#{ENV.fetch('RAILS_HOST')}#{request.fullpath.gsub('.png', '.html')}")
        #   screenshot = browser.screenshot(format: :png, encoding: :binary)
        #   browser.quit
        #   send_data(screenshot, type: "image/png", disposition: :inline)
        # end
        # format.jpg do
        #   browser = Ferrum::Browser.new(**FERRUM_OPTIONS)
        #   browser.go_to("#{ENV.fetch('RAILS_HOST')}#{request.fullpath.gsub('.jpg', '.html')}")
        #   screenshot = browser.screenshot(format: :jpeg, encoding: :binary, quality: 100)
        #   browser.quit
        #   send_data(screenshot, type: "image/jpg", disposition: :inline)
        # end
        format.html do
          render layout: true
        end
        format.svg do
          response.set_header("Cross-Origin-Resource-Policy", "cross-origin")

          if @activity[:name].present?
            response.set_header("Pragma", "no-cache")
            response.set_header("Expires", "0")
            expires_in 15.seconds, public: true
          end

          render layout: false
        end
      end
    end
  end

  private
    def generate_content(params)
      @background = params[:bg]
      @foreground = params[:fg]
      @bottom_line = params[:line]
      @display_username = params[:username] == "true"
      @large_image = nil
      @icon = nil

      current_user = DiscordBot.user_details
      @display_name = current_user&.display_name
      @username = current_user&.username
      @online_status = current_user&.online_status
      @device = current_user&.device
      @client_status = current_user&.client_status
      @avatar = current_user&.avatar
      activities = current_user&.activities
      activity = activities&.first

      if activity.blank?
        @activity = {
          name: nil,
          title: nil,
          details: nil,
          subdetails: nil,
          large_image: nil,
          icon: nil,
          details_width: 0,
          subdetails_width: 0
        }
        return
      end

      title = "Playing #{activity.name}"
      details = [activity.state, activity.details].compact_blank.join(" - ")
      subdetails = activity.assets&.large_text.to_s
      large_image = activity.assets&.large_image_url
      icon = ""

      activity_name = activity.name
      activity_type = activity.type
      activity_state = activity.state
      activity_details = activity.details
      activity_assets = activity.assets

      case activity_name
      when "Spotify"
        image_url = activity_assets&.large_image_url&.split(":")
        image_part = image_url&.last&.split(".")
        image_id = image_part&.first&.gsub("b273", "4851")
        large_image = "https://i.scdn.co/image/#{image_id}"
        title = "Listening on Spotify"
      when "Jellyfin"
        large_image = get_discord_external_asset_url(
          url: large_image,
          additional_params: "?fillWidth=64&quality=80"
        )
        details = activity_details&.remove!("Watching")&.strip unless activity_details&.include? "Movie"
        subdetails = activity_state
      when "Music"
        large_image = get_discord_external_asset_url(
          url: large_image
        )
        title = "Listening to #{activity_name}"
        details = activity_details
        subdetails = [activity_state, activity_assets&.large_text].compact_blank.join(" - ")
      else
        if large_image.present? || activity.application_id == ENV.fetch("DISCORD_APP_ID")
          large_image = get_discord_external_asset_url(
            url: large_image
          )
        end

        case activity_type
        when 0
          title = "Playing #{activity_name || 'Playing a game'}"
          details = details.presence || activity_name
          subdetails = subdetails.presence || get_playing_elapsed_time(activity.timestamps&.start)
        when 1
          title = "Streaming #{activity_name}"
        when 2
          title = "Listening to #{activity_name}"
        when 3
          title = "Watching on #{activity_name}"
        when 5
          title = "Competing #{activity_name}"
        else
          title = "Playing #{activity_name}"
        end
      end

      if large_image.blank? && activity.application_id.present?
        discord_api = DiscordAPI::Client.new
        game_icon_hash = discord_api.get_game_icon_hash(activity.application_id)
        large_image = get_game_icon_url(activity.application_id, game_icon_hash)
      end

      @activity = {
        name: activity_name,
        title:,
        details:,
        subdetails:,
        large_image:,
        icon:,
        details_width: estimate_text_width(details),
        subdetails_width: estimate_text_width(subdetails)
      }
    end

    def estimate_text_width(text)
      alphanumeric_regex = /[^a-zA-Z0-9_]/i
      symbol_regex = %r{[^ !@#$%^&*()+=\[\]{};':",./<>?-]}i
      alphanumeric = text.gsub(alphanumeric_regex, "")
      symbols = text.gsub(symbol_regex, "")
      non_alphanumeric = text.tr(symbols + alphanumeric, "").length * 14.5
      alphanumeric = alphanumeric.length * 8.91
      symbols = symbols.length * 7.0

      (alphanumeric + symbols + non_alphanumeric).ceil
    end

    def svg_request?
      request.format.svg?
    end
end
