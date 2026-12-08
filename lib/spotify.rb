# frozen_string_literal: true
# typed: true

module Spotify
  SPOTIFY_CLIENT_ID = Rails.application.credentials.config[:SPOTIFY_CLIENT_ID]
  SPOTIFY_CLIENT_SECRET = Rails.application.credentials.config[:SPOTIFY_CLIENT_SECRET]
  USER_AGENT = Rails.application.credentials.config[:USER_AGENT]
  ACCESS_TOKEN_URL = "https://accounts.spotify.com/api/token"
  SPOTIFY_BASE_URL = "https://api.spotify.com/v1"
  JSON_HEADER = {
    Accept: "application/json",
    "Content-Type": "application/json",
    "Accept-Encoding": "br,gzip,deflate",
    "User-Agent": USER_AGENT
  }.freeze

  class Auth
    include HTTParty

    persistent_connection_adapter name: "spotify",
      pool_size: 2,
      idle_timeout: 10,
      keep_alive: 30
    base_uri ACCESS_TOKEN_URL
    default_timeout 30
    open_timeout 10

    def access_token
      Rails.cache.fetch("SPOTIFY/ACCESS_TOKEN", expires_in: 1.hour, skip_nil: true) do
        res = self.class.post("/", headers: token_headers, body: "grant_type=client_credentials")
        break if res.code >= 300

        res["access_token"]
      end
    end

    private
      def token_headers
        authorization = Base64.urlsafe_encode64("#{SPOTIFY_CLIENT_ID}:#{SPOTIFY_CLIENT_SECRET}")
        {
          Authorization: "Basic #{authorization}",
          "Content-Type" => "application/x-www-form-urlencoded",
          "charset" => "utf-8"
        }
      end
  end

  class Client
    include HTTParty

    persistent_connection_adapter
    base_uri SPOTIFY_BASE_URL
    SPOTIFY_AUTH = Spotify::Auth.new
    default_timeout 30
    open_timeout 10

    def get_artists_images(ids:)
      return if ids.blank?

      headers = {
        **JSON_HEADER,
        Authorization: "Bearer #{SPOTIFY_AUTH.access_token}"
      }
      query = {
        ids:
      }

      cache_key = "SPOTIFY/#{ids.remove(',')}/ARTIST_IMAGES"
      if Rails.cache.exist? cache_key
        Rails.logger.tagged("CACHE".yellow, "Spotify.get_artists_images".yellow, cache_key.yellow) do
          Rails.logger.info("HIT".green)
        end
        artist_images = Rails.cache.fetch(cache_key)
      else
        Rails.logger.tagged("CACHE".yellow, "Spotify.get_artists_images".yellow, cache_key.yellow) do
          Rails.logger.info("MISS".red)
        end
        artist_images = Rails.cache.fetch(cache_key, expires_in: 1.month, skip_nil: true) do
          res = self.class.get("/artists", headers:, query:)
          break if res.code >= 300

          artists = JSON.parse(res.body)
          artists&.[]("artists")&.pluck("images")&.map { |x| x&.second&.[]("url") }
        end
      end

      artist_images
    end

    def get_artist_id_by_name(name:)
      return if name.blank?

      whitelist = SpotifyArtistWhitelist.find_by(name:)
      return whitelist.spotify_id if whitelist.present?

      headers = {
        **JSON_HEADER,
        Authorization: "Bearer #{SPOTIFY_AUTH.access_token}"
      }

      query = {
        q: name.downcase,
        type: "artist",
        limit: 1
      }

      cache_key = "SPOTIFY/#{name.downcase.gsub(/\s/, '_')}/ARTIST_ID"
      if Rails.cache.exist? cache_key
        Rails.logger.tagged("CACHE".yellow, "Spotify.get_artist_id_by_name".yellow, cache_key.yellow) do
          Rails.logger.info("HIT".green)
        end
        artist_id = Rails.cache.fetch(cache_key)
      else
        Rails.logger.tagged("CACHE".yellow, "Spotify.get_artist_id_by_name".yellow, cache_key.yellow) do
          Rails.logger.info("MISS".red)
        end
        artist_id = Rails.cache.fetch(cache_key, expires_in: 6.months, skip_nil: true) do
          res = self.class.get("/search", headers:, query:)
          break if res.code >= 300

          artist = JSON.parse(res.body)
          artist&.[]("artists")&.[]("items")&.first&.[]("id")
        end
      end

      artist_id
    end

    def get_album_art(album_id:)
      return if album_id.blank?

      headers = {
        **JSON_HEADER,
        Authorization: "Bearer #{SPOTIFY_AUTH.access_token}"
      }

      cache_key = "SPOTIFY/#{album_id}/ALBUM_ART"
      if Rails.cache.exist? cache_key
        Rails.logger.tagged("CACHE".yellow, "Spotify.get_album_art".yellow, cache_key.yellow) do
          Rails.logger.info("HIT".green)
        end
        album_art = Rails.cache.fetch(cache_key)
      else
        Rails.logger.tagged("CACHE".yellow, "Spotify.get_album_art".yellow, cache_key.yellow) do
          Rails.logger.info("MISS".red)
        end
        album_art = Rails.cache.fetch(cache_key, expires_in: 6.months, skip_nil: true) do
          res = self.class.get("/albums/#{album_id}", headers:)
          break if res.code >= 300

          album = JSON.parse(res.body)
          album&.[]("images")&.first&.[]("url")
        end
      end

      album_art
    end
  end
end
