# frozen_string_literal: true
# typed: true

require "sorbet-runtime"

module Shoko
  SHOKO_API_KEY = Rails.application.credentials.config[:SHOKO_API_KEY]
  BASE_URL = Rails.application.credentials.config[:SHOKO_BASE_URL]
  USER_AGENT = Rails.application.credentials.config[:USER_AGENT]
  JSON_HEADER = {
    Accept: "text/plain",
    "Content-Type": "application/json",
    "Accept-Encoding": "br,gzip,deflate",
    "User-Agent": USER_AGENT,
    ApiKey: SHOKO_API_KEY
  }.freeze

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

    persistent_connection_adapter name: "shoko",
      pool_size: 2,
      idle_timeout: 10,
      keep_alive: 30
    base_uri BASE_URL

    def initialize
      @options = {
        headers: {
          **JSON_HEADER
        },
        timeout: 10,
        format: :plain
      }
    end

    def find_series(name:, year:, mal_id:, alternatives: [])
      url = "/Series/Search"
      series = T.let(nil, T.nilable(T::Array[T.untyped]))
      name = name.downcase
      log_tag = "Shoko.find_series".yellow

      cache_hash = Digest::SHA256.hexdigest("#{name}-#{year}")
      cache_key = "SHOKO/SERIES/#{cache_hash}"
      if Rails.cache.exist? cache_key
        Rails.logger.tagged("CACHE".yellow, log_tag, cache_key.yellow) do
          Rails.logger.info("HIT".green)
        end
        return Rails.cache.fetch(cache_key)
      end

      Rails.logger.tagged("CACHE".yellow, log_tag, cache_key.yellow) do
        Rails.logger.info("MISS".red)
      end

      possible_queries = [
        { name:, mal_id: },
        { name: sanitize(name), mal_id: },
        { name: alternative(name), mal_id: }
      ]
      if year.present?
        possible_queries += [
          { name: "#{name} (#{year})", mal_id: },
          { name: "#{sanitize(name)} (#{year})", mal_id: },
          { name: "#{alternative(name)} (#{year})", mal_id: }
        ]
      end

      alternatives.each do |alt|
        alt_name = alt&.[](:name)&.downcase
        alt_year = alt&.[](:year)
        alt_mal_id = alt&.[](:mal_id)

        if alt_name.present?
          possible_queries += [
            { name: alt_name, mal_id: },
            { name: sanitize(alt_name), mal_id: alt_mal_id },
            { name: alternative(alt_name), mal_id: alt_mal_id }
          ]
        end

        next if alt_year.blank?

        possible_queries += [
          { name: "#{alt_name} (#{year})", mal_id: alt_mal_id },
          { name: "#{sanitize(alt_name)} (#{alt_year})", mal_id: alt_mal_id },
          { name: "#{alternative(alt_name)} (#{alt_year})", mal_id: alt_mal_id }
        ]
      end
      possible_queries.uniq!

      Rails.logger.tagged("SHOKO".yellow, log_tag, name.yellow) do
        Rails.logger.info("START".green)
      end

      index = 0
      loop do
        break if index > possible_queries.length - 1

        query = {
          query: possible_queries[index]&.[](:name),
          fuzzy: true,
          limit: 5
        }
        res = self.class.get(url, query:, **@options)
        raise ApiError.new(res.body.to_json, res.code) unless res.success?

        res = JSON.parse res.body, symbolize_names: true
        if res.is_a?(Array) && !res.empty?
          series = res.find do |x|
            mal_ids = x&.[](:IDs)&.[](:MAL)
            mal_ids&.include?(possible_queries[index]&.[](:mal_id))
          end
          series ||= res.find { |x| x&.[](:Distance)&.<= 0.5 }
          break if series.present?
        end

        Rails.logger.tagged("SHOKO".yellow, log_tag, possible_queries[index]&.[](:name)&.yellow) do
          Rails.logger.info("NOT FOUND".red)
        end
        index += 1
      end

      return series if series.blank?

      Rails.cache.write(cache_key, series, expires_in: 3.months)
      series
    rescue HTTParty::Error, ApiError, JSON::ParserError, PersistentHTTP::Error => e
      Rails.logger.tagged("SHOKO".yellow, log_tag, name.yellow) do
        Rails.logger.error("ERROR: #{e.message}".red)
      end

      nil
    end

    def get_fanart_by_series(series:)
      ids = series&.[](:IDs)&.[](:ID)
      series_id = ids&.to_s
      return nil if series_id.blank?

      cache_key = "SHOKO/FANART/#{series_id}"
      fanart_url = nil
      url = "/Series/#{series_id}/Images"
      log_tag = "Shoko.get_series_fanart_by_name".yellow

      if Rails.cache.exist? cache_key
        Rails.logger.tagged("CACHE".yellow, log_tag, cache_key.yellow) do
          Rails.logger.info("HIT".green)
        end
        return Rails.cache.fetch(cache_key)
      end

      Rails.logger.tagged("CACHE".yellow, log_tag, cache_key.yellow) do
        Rails.logger.info("MISS".red)
      end

      res = self.class.get(url, **@options)
      raise ApiError.new(res.body.to_json, res.code) unless res.success?

      res = JSON.parse res.body, symbolize_names: true
      if res&.[](:Backdrops).blank?
        Rails.logger.tagged("SHOKO".yellow, log_tag, series_id&.yellow) do
          Rails.logger.info("NO FANARTS".red)
        end
        return fanart_url
      end

      Rails.logger.tagged("SHOKO".yellow, log_tag, series&.[](:match)&.yellow) do
        Rails.logger.info("FOUND".green)
      end

      fanart = res[:Backdrops].min_by { |x| x[:Preferred] ? 0 : 1 }
      id = fanart[:UID]

      Rails.cache.fetch(cache_key, expires_in: 3.months, skip_nil: true) do
        get_fanart_url(id:)
      end
    rescue HTTParty::Error, ApiError, JSON::ParserError, PersistentHTTP::Error => e
      Rails.logger.tagged("SHOKO".yellow, log_tag, series_id&.yellow) do
        Rails.logger.error("ERROR".red, e.message)
      end

      nil
    end

    private
      def get_fanart_url(id:)
        "#{BASE_URL}Image/#{id}"
      end

      def alternative(string)
        string = string.gsub(/\b(wo)\b/, "o")
        string = string.gsub(/★|☆/, " ")
        string = string.gsub(/ü/, "u")
        string = string.gsub("mahoutsukai", "mahou tsukai")
        string = string.gsub(/[\[\]]/, "")
        string = string.gsub(/(season|part) \d+/, "")
        string = string.gsub(/\d+$/, "")
        string = string.gsub(/(\d{1}st|\d{1}nd|\d{1}rd|\d+th) season/, "")
        string.strip!
        string
      end

      def sanitize(string)
        whitelisted_regex = %r{[^0-9A-Za-z \-:!/().?,★☆×'";\[\]]}
        string = string.gsub(whitelisted_regex, "")
        string = string.gsub(/(?<=\s)-(?=[A-Za-z])/, "")
        string = string.gsub(/(?<=[A-Za-z])-(?=\s)/, "")
        string.strip!
        string
      end
  end
end
