# frozen_string_literal: true
# typed: true

require "sorbet-runtime"

module ListenBrainz
  LISTENBRAINZ_USER_TOKEN = Rails.application.credentials.config[:LISTENBRAINZ_USER_TOKEN]
  USER_AGENT = Rails.application.credentials.config[:USER_AGENT]
  CAA_BASE_URL = "https://coverartarchive.org/"
  BASE_URL = "https://api.listenbrainz.org/1/"
  JSON_HEADER = {
    Accept: "application/json",
    "Content-Type": "application/json",
    "Accept-Encoding": "br,gzip,deflate",
    "User-Agent": USER_AGENT,
    Authorization: "Token #{LISTENBRAINZ_USER_TOKEN}"
  }.freeze
  LISTENBRAINZ_URL = "https://listenbrainz.org"
  CACHE_TAG = "CACHE".yellow

  class Error < StandardError; end

  class ApiError < Error
    attr_reader :code

    def initialize(message, code = nil)
      super(message)
      @code = code
    end
  end

  class Client
    include HTTParty
    extend SafeHttp

    base_uri BASE_URL
    open_timeout 10
    read_timeout 25
    persistent_connection_adapter name: "listenbrainz",
      pool_size: 4,
      idle_timeout: 10,
      keep_alive: 30,
      open_timeout: 10,
      read_timeout: 25

    def get_recent_tracks(user:, limit:)
      headers = {
        **JSON_HEADER
      }
      query = {
        count: limit
      }
      log_tag = "ListenBrainz.get_recent_tracks".yellow
      cache_key = "LISTENBRAINZ/#{user}/RECENT_TRACKS"
      cached = Rails.cache.read(cache_key)

      if cached.present? && Time.current < cached[:fresh_until]
        Rails.logger.tagged(CACHE_TAG, log_tag, user.to_s.yellow) do
          Rails.logger.info("HIT".green)
        end
        return cached[:data]
      end

      res = self.class.safe_get("/user/#{user}/listens", headers:, query:, max_retries: 1)
      raise ApiError.new("ListenBrainz request failed", 503) unless res
      raise ApiError.new(res["error"], res["code"]) unless res.success?

      Rails.logger.tagged("LISTENBRAINZ".yellow, "get_recent_tracks".yellow, "response".yellow) do
        Rails.logger.debug { "RESPONSE: #{res}" }
      end

      return if res&.[]("payload")&.[]("listens").blank?

      Rails.cache.write(
        cache_key,
        {
          data: res["payload"],
          fresh_until: 10.minutes.from_now
        },
        expires_in: 12.hours
      )
      res["payload"]
    rescue HTTParty::Error, ApiError => e
      if cached.present?
        Rails.logger.tagged(CACHE_TAG, log_tag, user.to_s.yellow) do
          Rails.logger.warn("SERVING STALE DATA DUE TO AN ERROR: ".yellow + e.message.to_s.red)
        end
        return cached[:data]
      end

      Rails.logger.tagged("LISTENBRAINZ".yellow, log_tag, user.to_s.yellow) do
        Rails.logger.error("ERROR: #{e.message}".red)
      end

      raise e
    end

    def get_now_playing(user:)
      headers = {
        **JSON_HEADER
      }
      log_tag = "ListenBrainz.get_now_playing".yellow
      cache_key = "LISTENBRAINZ/#{user}/NOW_PLAYING"

      if Rails.cache.exist?(cache_key)
        Rails.logger.tagged(CACHE_TAG, log_tag, user.to_s.yellow) do
          Rails.logger.info("HIT".green)
        end
        return Rails.cache.fetch(cache_key)
      end

      Rails.logger.tagged(CACHE_TAG, log_tag, cache_key.yellow) do
        Rails.logger.info("MISS".red)
      end

      res = self.class.safe_get("/user/#{user}/playing-now", headers:, max_retries: 1)
      raise ApiError.new("ListenBrainz request failed", 503) unless res
      raise ApiError.new(res["error"], res["code"]) unless res.success?

      Rails.logger.tagged("LISTENBRAINZ".yellow, "get_now_playing".yellow, "response".yellow) do
        Rails.logger.debug { "RESPONSE: #{res}" }
      end

      if res&.[]("payload")&.[]("listens").blank?
        Rails.cache.write(cache_key, {}, expires_in: 2.minutes)
        return {}
      end

      Rails.cache.write(cache_key, res["payload"], expires_in: 1.minute)
      res["payload"]
    rescue HTTParty::Error, ApiError => e
      Rails.logger.tagged("LISTENBRAINZ".yellow, log_tag, user.to_s.yellow) do
        Rails.logger.error("ERROR: #{e.message}".red)
      end

      {}
    end

    def get_loved_tracks(user:, offset: 0)
      headers = {
        **JSON_HEADER
      }

      data = []
      query = {
        score: 1,
        count: 1000,
        offset:
      }
      log_tag = "ListenBrainz.get_loved_tracks".yellow

      res = self.class.safe_get("/feedback/user/#{user}/get-feedback", headers:, query:)
      raise ApiError.new("ListenBrainz request failed", 503) unless res
      raise ApiError.new(res["error"], res["code"]) unless res.success?

      result = res.to_h
      data.push(*result["feedback"])
      total = result["total_count"].to_i
      ratelimit_remaining = res.headers["x-ratelimit-remaining"].to_i

      { data:, total:, ratelimit_remaining: }
    rescue HTTParty::Error, ApiError => e
      Rails.logger.tagged("LISTENBRAINZ".yellow, log_tag, user.to_s.yellow) do
        Rails.logger.error("ERROR: #{e.message}".red)
      end

      raise e
    end

    def get_top_artists(user:, period:, limit:)
      headers = {
        **JSON_HEADER
      }
      query = {
        count: limit,
        range: period
      }
      log_tag = "ListenBrainz.get_top_artists".yellow

      cache_key = "LISTENBRAINZ/#{user}/TOP_ARTISTS"
      if Rails.cache.exist? cache_key
        Rails.logger.tagged("CACHE".yellow, log_tag, cache_key.yellow) do
          Rails.logger.info("HIT".green)
        end
        top_artists = Rails.cache.fetch(cache_key)
      else
        Rails.logger.tagged("CACHE".yellow, log_tag, cache_key.yellow) do
          Rails.logger.info("MISS".red)
        end
        top_artists = Rails.cache.fetch(cache_key, expires_in: 1.month, skip_nil: true) do
          res = self.class.safe_get("/stats/user/#{user}/artists", headers:, query:)
          raise ApiError.new("ListenBrainz request failed", 503) unless res
          raise ApiError.new(res["error"], res["code"]) unless res.success?

          Rails.logger.tagged("LISTENBRAINZ".yellow, log_tag, user.to_s.yellow) do
            Rails.logger.info(res["payload"]["artists"])
          end

          artists = res.dig("payload", "artists") || []
          return artists if artists.blank?

          res["payload"]["artists"].map.with_index do |artist, index|
            {
              name: artist["artist_name"],
              mbid: artist["artist_mbid"],
              playcount: artist["listen_count"],
              rank: index + 1,
              url: "#{LISTENBRAINZ_URL}/artist/#{artist['artist_mbid']}"
            }
          end
        end
      end

      top_artists
    rescue HTTParty::Error, ApiError => e
      Rails.logger.tagged("LISTENBRAINZ".yellow, log_tag, user.to_s.yellow) do
        Rails.logger.error("ERROR: #{e.message}".red)
      end

      raise e
    end
  end

  def self.get_cover_art_url(track:, size:)
    track_metadata = track&.dig("track_metadata")
    return nil unless track_metadata.present? && size.present?

    track_artist = track_metadata["artist_name"]
    track_name = track_metadata["track_name"]
    release_mbid = track_metadata.dig("mbid_mapping", "release_mbid")
    release_group_mbid = track_metadata.dig("mbid_mapping", "release_group_mbid")
    caa_id = track_metadata.dig("mbid_mapping", "caa_id") || track_metadata.dig("additional_info", "caa_id")
    caa_release_mbid = track_metadata.dig("mbid_mapping", "caa_release_mbid") ||
                       track_metadata.dig("additional_info", "caa_release_mbid")
    fallback_release_mbid = track_metadata.dig("additional_info", "release_mbid")
    fallback_release_group_mbid = track_metadata.dig("additional_info", "release_group_mbid")

    identifier = caa_release_mbid || release_mbid || release_group_mbid || caa_id ||
                 fallback_release_mbid || fallback_release_group_mbid ||
                 "#{track_artist} #{track_name}".parameterize
    cache_hash = Digest::SHA256.hexdigest("#{identifier}-#{size}").upcase
    cache_key = "LISTENBRAINZ/COVER_ART/#{cache_hash}"

    cached = Rails.cache.read(cache_key)
    unless cached.nil?
      Rails.logger.tagged("CACHE".yellow, "ListenBrainz.get_cover_art_url".yellow, cache_key.yellow,
        "#{track_artist}-#{track_name}-#{size}".yellow, cache_key.yellow) do
        Rails.logger.info("HIT".green)
      end
      return cached.presence
    end

    candidate_urls = []
    # 1. Exact CAA ID from ListenBrainz mapping (highest hit accuracy)
    if caa_id.present? && caa_release_mbid.present?
      candidate_urls << "#{CAA_BASE_URL}release/#{caa_release_mbid}/#{caa_id}-#{size}"
    end
    # 2. Mapped release & release-group
    candidate_urls << "#{CAA_BASE_URL}release/#{release_mbid}/front-#{size}" if release_mbid.present?
    candidate_urls << "#{CAA_BASE_URL}release-group/#{release_group_mbid}/front-#{size}" if release_group_mbid.present?
    # 3. Submitted additional_info fallbacks
    candidate_urls << "#{CAA_BASE_URL}release/#{fallback_release_mbid}/front-#{size}" if fallback_release_mbid.present?
    if fallback_release_group_mbid.present?
      candidate_urls << "#{CAA_BASE_URL}release-group/#{fallback_release_group_mbid}/front-#{size}"
    end

    unique_urls = candidate_urls.uniq
    Rails.logger.tagged("LISTENBRAINZ".yellow, "get_cover_art_url".yellow, "candidate_urls".yellow) do
      Rails.logger.debug(unique_urls)
    end

    url = T.let(nil, T.nilable(String))
    had_failure = T.let(false, T::Boolean)
    unique_urls.each do |candidate_url|
      res = HTTParty.get(
        candidate_url,
        follow_redirects: true,
        format: :plain,
        open_timeout: 10,
        read_timeout: 30,
        headers: {
          "Accept-Encoding": "br,gzip,deflate",
          "User-Agent" => USER_AGENT
        }
      )

      next unless res.success? && res.body.present?

      mime_type = res.content_type.presence || "image/jpeg"
      url = "data:#{mime_type};base64,#{Base64.strict_encode64(res.body)}"
      break
    rescue StandardError
      had_failure = true
      next
    end

    if url.present?
      Rails.cache.write(cache_key, url, expires_in: 1.month)
      url
    else
      Rails.logger.tagged("LISTENBRAINZ".yellow, "get_cover_art_url".yellow,
        "#{track_artist}-#{track_name}-#{size}".yellow, cache_key) do
        Rails.logger.warn("No cover art found".red)
      end
      # Write "" instead of nil so Rails.cache.read distinguishes a cached miss from an uncached key
      # Cache for 1 hour on failure, 1 day if confirmed not found
      Rails.cache.write(cache_key, "", expires_in: had_failure ? 1.hour : 1.day)
      nil
    end
  end
end
