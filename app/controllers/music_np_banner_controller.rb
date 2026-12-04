# frozen_string_literal: true
# typed: true

require "last_fm"
require "listen_brainz"
require "spotify"

class MusicNpBannerController < ApplicationController
  include ListenBrainzTracker

  before_action :set_no_cache_headers

  unless Rails.env.development?
    content_security_policy(only: %i[lastfm listenbrainz]) do |policy|
      policy.img_src.reject! { |x| x == :data }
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
      format.html { render layout: "music-np-banner" }
      format.svg
    end
  end

  def generate_lastfm_content(params)
    @background = params[:bg]
    @foreground = params[:fg]
    @bottom_line = params[:line]

    lastfm = LastFM::Client.new
    recent = lastfm.get_recent_tracks(user: ENV.fetch("LASTFM_USERNAME"), limit: 1, extended: 1)

    if @recent.is_a? Array
      timestamp = recent.last["date"]["uts"].to_i
      recent = recent.first
    else
      timestamp = recent["date"]["uts"].to_i
    end

    album_art = LastFM.get_cover_art_url(@recent)
    elapsed_time = Time.zone.at(Time.zone.now - Time.zone.at(timestamp)).utc.strftime "%M:%S"
    track_name = recent&.[]("name")
    artist_name = recent&.[]("artist")&.[]("name")
    album_name = recent&.[]("album")&.[]("#text")
    is_now_playing = recent&.[]("@attr")&.[]("nowplaying").present?
    is_loved = recent["loved"] == "1"
    artist_url = recent&.[]("artist")&.[]("url")
    album_url = "https://musicbrainz.org/release/#{recent&.[]('album')&.[]('mbid')}" if recent&.[]("album")&.[]("mbid")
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

  def listenbrainz
    generate_listenbrainz_content(params)
  rescue ListenBrainz::ApiError, Net::OpenTimeout, Net::ReadTimeout
    @data = {}
  ensure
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
      format.html { render layout: "music-np-banner" }
      format.svg
    end
  end

  def generate_listenbrainz_content(params)
    @background = params[:bg]
    @foreground = params[:fg]
    @bottom_line = params[:line]

    fetch_listenbrainz_user_activity
  end
end
