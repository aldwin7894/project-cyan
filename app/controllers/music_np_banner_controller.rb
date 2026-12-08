# frozen_string_literal: true
# typed: true

require "last_fm"
require "listen_brainz"
require "spotify"

class MusicNpBannerController < ActionController::API
  include AbstractController::Callbacks
  include ActionController::ConditionalGet
  include ActionController::ContentSecurityPolicy
  include ActionController::Helpers
  include ActionController::MimeResponds
  include ActionView::Layouts
  include ListenBrainzTracker

  helper ApplicationHelper
  layout "music-np-banner"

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
  #   window_size: [600, 122],
  #   browser_path: "/usr/bin/microsoft-edge-beta",
  #   browser_options: {
  #     'no-sandbox': nil,
  #     'no-first-run': nil
  #   },
  #   timeout: 60,
  #   pending_connection_errors: false
  # }

  def lastfm
    generate_lastfm_content(params)
  rescue LastFM::ApiError, Net::OpenTimeout, Net::ReadTimeout
    @data = {}
  ensure
    if @data[:track_name].blank?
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
    elsif stale?(
      etag: [@data.except(:elapsed_time), @background, @foreground, @bottom_line], public: true
    )
      if @data[:track_name].present? || stale?(
        etag: [@data.except(:elapsed_time), @background, @foreground, @bottom_line], public: true
      )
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

            if @data[:track_name].present?
              response.set_header("Pragma", "no-cache")
              response.set_header("Expires", "0")
              expires_in 15.seconds, public: true
            end

            render layout: false
          end
        end
      end
    end
  end

  def listenbrainz
    generate_listenbrainz_content(params)
  rescue ListenBrainz::ApiError, Net::OpenTimeout, Net::ReadTimeout
    @data = {}
  ensure
    if @data[:track_name].blank?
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
    elsif @data[:track_name].present? && stale?(
      etag: [@data.except(:elapsed_time), @background, @foreground, @bottom_line], public: true
    )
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

          if @data[:track_name].present?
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
    def generate_lastfm_content(params)
      @background = params[:bg]
      @foreground = params[:fg]
      @bottom_line = params[:line]

      lastfm = LastFM::Client.new
      recent = lastfm.get_recent_tracks(user: ENV.fetch("LASTFM_USERNAME"), limit: 1, extended: 1)

      if recent.is_a? Array
        timestamp = recent.last["date"]["uts"].to_i
        recent = recent.first
      else
        timestamp = recent["date"]["uts"].to_i
      end

      album_art = LastFM.get_cover_art_url(recent)
      elapsed_time = Time.zone.at(Time.zone.now - Time.zone.at(timestamp)).utc.strftime "%M:%S"
      track_name = recent&.[]("name")
      artist_name = recent&.[]("artist")&.[]("name")
      album_name = recent&.[]("album")&.[]("#text")
      is_now_playing = recent&.[]("@attr")&.[]("nowplaying").present?
      is_loved = recent["loved"] == "1"
      artist_url = recent&.[]("artist")&.[]("url")
      if recent&.[]("album")&.[]("mbid")
        album_url = "https://musicbrainz.org/release/#{recent&.[]('album')&.[]('mbid')}"
      end
      recording_url = recent&.[]("url")

      @data = {
        track_name:,
        artist_name:,
        album_name:,
        timestamp:,
        elapsed_time:,
        album_art:,
        is_loved:,
        is_now_playing:,
        artist_url:,
        album_url:,
        recording_url:
      }
    end

    def generate_listenbrainz_content(params)
      @background = params[:bg]
      @foreground = params[:fg]
      @bottom_line = params[:line]

      fetch_listenbrainz_user_activity
    end

    def svg_request?
      request.format.svg?
    end
end
