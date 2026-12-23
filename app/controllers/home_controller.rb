# frozen_string_literal: true
# typed: true

require "shoko"
require "fanart"
require "subsonic"

class HomeController < ApplicationController
  include FormatDateHelper
  include Turbo::Frames::FrameRequest
  include ListenBrainzTracker

  layout "application"
  before_action :check_if_turbo_frame,
    only: %i[music_stats music_top_artists anilist_user_statistics anilist_user_activities watched_anime_section
             watched_movie_section]

  ANIME_FORMATS = %w[TV TV_SHORT ONA].freeze
  IGNORED_USER_STATUS = ["plans to watch", "paused watching", "dropped"].freeze
  ANIME_RELATIONS = %w[PREQUEL SEQUEL PARENT SIDE_STORY ALTERNATIVE].freeze
  ALTERNATIVE_FORMATS = %w[TV ONA MOVIE].freeze

  def index
    @game_ids = GameId.where(status: 1).order(id: :asc)
  end

  def anilist_user_statistics
    user_id = ENV.fetch("ANILIST_USER_ID")
    colors = ["#cc333f", "#00a0b0", "#eb6841", "#f6a4b8", "#edc951", "#b3cc57"]
    @user_statistics = AnilistUserStatistic
                         .find(user_id)
                         &.[]("statistics")
                         &.[]("anime") || {}

    case turbo_frame_request_id
    when "favorite_anime_genres"
      # genre stats
      genre_statistics = @user_statistics["genres"].first(6)&.map do |genre|
        { name: genre["genre"], count: genre["count"].to_i, score: genre["weightedScore"].to_f }
      end
      @genre_list = genre_statistics&.map&.with_index do |genre, index|
        {
          label: "#{genre[:name]} (#{genre[:score]}☆)",
          value: genre[:count],
          backgroundColor: colors[index]
        }
      end
      @genre_chart_data = JSON.generate({
        labels: @genre_list&.pluck(:label) || [],
        datasets: [
          {
            label: "Anime Count",
            data: @genre_list&.pluck(:value) || [],
            backgroundColor: @genre_list&.pluck(:backgroundColor) || [],
            hoverOffset: 4
          }
        ]
      })
    when "favorite_anime_studios"
      # studio stats
      studio_statistics = @user_statistics["studios"]&.first(6)&.map do |studio|
        { name: studio["studio"]["name"], count: studio["count"].to_i, score: studio["weightedScore"].to_f }
      end
      @studio_list = studio_statistics&.map&.with_index do |studio, index|
        {
          label: "#{studio[:name]} (#{studio[:score]}☆)",
          value: studio[:count],
          backgroundColor: colors[index]
        }
      end
      @studio_chart_data = JSON.generate({
        labels: @studio_list&.pluck(:label) || [],
        datasets: [
          {
            label: "Anime Count",
            data: @studio_list&.pluck(:value) || [],
            backgroundColor: @studio_list&.pluck(:backgroundColor) || [],
            hoverOffset: 4
          }
        ]
      })
    when "total_watched_anime"
      @total_watched_anime_time_mins = @user_statistics&.[]("minutesWatched").to_i
      @total_watched_anime_time = format_date(@total_watched_anime_time_mins * 60)
      @total_watched_anime_ep = @user_statistics&.[]("episodesWatched").to_i

      statuses = @user_statistics["statuses"].to_a
      @total_completed_anime = statuses.find { |x| x["status"] == "COMPLETED" }&.[]("count").to_i
      @total_planning_anime = statuses.find { |x| x["status"] == "PLANNING" }&.[]("count").to_i
      @total_dropped_anime = statuses.find { |x| x["status"] == "DROPPED" }&.[]("count").to_i
      @total_current_anime = statuses.find { |x| x["status"] == "CURRENT" }&.[]("count").to_i
      @total_paused_anime = statuses.find { |x| x["status"] == "PAUSED" }&.[]("count").to_i
    when "total_watched_anime_movie"
      @total_watched_anime_movie_time_mins = @user_statistics["formats"]
                                               .to_a
                                               .select { |x| ANIME_FORMATS.exclude? x["format"] }
                                               .sum { |x| x&.[]("minutesWatched").to_i }
      @total_watched_anime_movie_time = format_date(@total_watched_anime_movie_time_mins * 60)
      @total_watched_anime_movie = @user_statistics["formats"].to_a
                                     .select { |x| ANIME_FORMATS.exclude? x["format"] }
                                     .sum { |x| x&.[]("count").to_i }
    else return render nothing: true
    end

    render template: "home/#{turbo_frame_request_id}", layout: false if turbo_frame_request?
  rescue StandardError => e
    render_empty(e)
  end

  def anilist_user_activities
    now = Time.zone.now.beginning_of_day
    last_week_start = (now - 1.week).beginning_of_week.to_i
    last_week_end = (now - 1.week).end_of_week.to_i
    turbo_frame = turbo_frame_request_id

    case turbo_frame_request_id
    when "last_watched"
      last_watched = AnilistActivity
                       .order(id: :desc)
                       .where.in("media.format": ANIME_FORMATS)
                       .and.not_in(status: IGNORED_USER_STATUS)
                       .limit(1)
                       &.first
      @last_watched = user_activity_fetch_fanart(activity: last_watched)
    when "last_watched_movie"
      last_watched_movie = AnilistActivity
                             .order(id: :desc)
                             .where("media.format": "MOVIE")
                             .and.not_in(status: IGNORED_USER_STATUS)
                             .limit(1)
                             &.first
      @last_watched_movie = user_activity_fetch_fanart(activity: last_watched_movie)
    when /watched_anime_\d+_\d+/
      @index = turbo_frame_request_id.scan(/\d+/).first.to_i
      sliced = AnilistActivity
                 .order(id: :desc)
                 .where.in("media.format": ANIME_FORMATS)
                 .and.not_in(status: IGNORED_USER_STATUS)
                 &.each_slice(6)
      @watched_anime = sliced&.to_a&.[](@index)
      turbo_frame = "watched_anime"
    when /watched_movie_\d+_\d+/
      @index = turbo_frame_request_id.scan(/\d+/).first.to_i
      sliced = AnilistActivity
                 .order(id: :desc)
                 .not_in("media.format": ANIME_FORMATS)
                 .and.not_in(status: IGNORED_USER_STATUS)
                 &.each_slice(6)
      @watched_movie = sliced&.to_a&.[](@index)
      turbo_frame = "watched_movie"
    when "total_watched_anime_last_week"
      watched_last_week = AnilistActivity
                            .order(id: :desc)
                            .where(createdAt: { "$gte": last_week_start, "$lte": last_week_end })
                            .and.not_in(status: IGNORED_USER_STATUS)
      @total_watched_anime_time_last_week_mins = watched_last_week
                                                   .sum { |x| media = x&.[]("media"); media&.[]("duration").to_i }
      @total_watched_anime_time_last_week = format_date(@total_watched_anime_time_last_week_mins * 60)
      @total_watched_anime_ep_last_week = watched_last_week.size
    when "total_watched_anime_movie_last_week"
      watched_last_week = AnilistActivity
                            .order(id: :desc)
                            .not_in("media.format": ANIME_FORMATS)
                            .and(createdAt: { "$gte": last_week_start, "$lte": last_week_end })
                            .and.not_in(status: IGNORED_USER_STATUS)
      @total_watched_anime_movie_time_last_week_mins = watched_last_week
                                                         .sum { |x| media = x&.[]("media"); media&.[]("duration").to_i }
      @total_watched_anime_movie_time_last_week = format_date(@total_watched_anime_movie_time_last_week_mins * 60)
      @total_watched_anime_movie_last_week = watched_last_week.size
    else return render nothing: true
    end

    render template: "home/#{turbo_frame}", layout: false if turbo_frame_request?
  rescue StandardError => e
    render_empty(e)
  end

  def watched_anime_section
    @watched_anime = AnilistActivity
                       .order(id: :desc)
                       .where.in("media.format": ANIME_FORMATS)
                       .and.not_in(status: IGNORED_USER_STATUS)
    render template: "home/#{turbo_frame_request_id}", layout: false if turbo_frame_request?
  rescue StandardError => e
    render_empty(e)
  end

  def watched_movie_section
    @watched_movie = AnilistActivity
                       .order(id: :desc)
                       .where
                       .not_in("media.format": ANIME_FORMATS)
                       .and
                       .not_in(status: IGNORED_USER_STATUS)
    render template: "home/#{turbo_frame_request_id}", layout: false if turbo_frame_request?
  rescue StandardError => e
    render_empty(e)
  end

  def music_stats
    @album_art = nil
    fetch_listenbrainz_user_activity(album_art_size: 500)

    render template: "home/music_stats", layout: false if turbo_frame_request?
  rescue ListenBrainz::ApiError
    @album_art = nil
    render template: "home/music_stats", layout: false if turbo_frame_request?
  end

  def music_top_artists
    listenbrainz = ListenBrainz::Client.new
    subsonic = Subsonic::Client.new
    fanart = Fanart::Client.new
    @music_top_artists = listenbrainz.get_top_artists(user: ENV.fetch("LISTENBRAINZ_USERNAME"), period: "all_time",
      limit: 20)

    @music_top_artists.map! do |artist|
      image = subsonic.get_artist_image(name: artist[:name])
      image ||= fanart.get_fanart_by_mbid_id(mbid_id: artist[:mbid]) if artist[:mbid].present?
      artist[:image] = image
      artist
    end

    render template: "home/music_top_artists", layout: false if turbo_frame_request?
  rescue ListenBrainz::ApiError
    @music_top_artists = []
    render template: "home/music_top_artists", layout: false if turbo_frame_request?
  end

  def browserconfig
    # browserconfig.xml
  end

  def site
    # site.webmanifest
  end

  def ping
    render plain: "Welcome to project-cyan"
  end

  private
    def render_empty(exception)
      safe_action = action_name.to_s.gsub(/[\r\n]/, " ")
      logger.tagged("ERROR", "HomeController", safe_action) do
        sanitized_class = exception.class.to_s.gsub(/[\r\n]/, " ")
        sanitized = exception.message.gsub(/[\r\n]/, " ")
        logger.error("#{sanitized_class}: #{sanitized}")
      end

      respond_to do |format|
        format.html do
          render template: "home/#{turbo_frame_request_id}", layout: false if turbo_frame_request?
          render nothing: true
        end
      end
    end

    def user_activity_fetch_fanart(activity:)
      return {} if activity.blank?

      user_activity = activity.deep_dup
      name = if user_activity["media"]["format"] == "TV" && user_activity["media"]["countryOfOrigin"] != "CN"
               user_activity["media"]["title"]["userPreferred"]
             else
               user_activity["media"]["title"]["english"]
             end
      name ||= user_activity["media"]["title"]["userPreferred"]
      year = user_activity["media"]["seasonYear"]
      mal_id = user_activity["media"]["idMal"]
      edges = user_activity["media"]["relations"]["edges"]
      filtered_edges = edges.select do |x|
        ANIME_RELATIONS.include?(x["relationType"]) && ALTERNATIVE_FORMATS.include?(x["node"]["format"])
      end
      alternatives = filtered_edges.map do |x|
        {
          name: x["node"]["title"]["userPreferred"],
          year: x["node"]["seasonYear"],
          mal_id: x["node"]["idMal"]
        }
      end

      shoko = Shoko::Client.new
      series = shoko.find_series(name:, year:, mal_id:, alternatives:)
      return user_activity if series.blank?

      fanart_url = shoko.get_fanart_by_series(series:)

      ids = series&.[](:IDs)
      tvdb_id = ids&.[](:TvDB)&.first
      tmdb_ids = ids&.[](:TMDB)
      tmdb_id = tmdb_ids&.[](:Movie)&.first
      tmdb_id ||= tmdb_ids&.[](:Show)&.first

      if fanart_url.blank? && (tvdb_id.present? || tmdb_id.present?)
        fanart = Fanart::Client.new
        fanart_url ||= fanart.get_fanart_by_tmdb_id(tmdb_id:) if tmdb_id.present?
        fanart_url ||= fanart.get_fanart_by_tvdb_id(tvdb_id:) if tvdb_id.present?
      end

      user_activity["media"]["bannerImage"] = fanart_url if fanart_url.present?
      user_activity
    end

    def check_if_turbo_frame
      head(:unprocessable_content) unless turbo_frame_request?
    end
end
