# frozen_string_literal: true
# typed: true

require "listen_brainz"
require "spotify"

module ListenBrainzTracker
  extend ActiveSupport::Concern

  def fetch_listenbrainz_user_activity(album_art_size: 250)
    listenbrainz = ListenBrainz::Client.new
    spotify = Spotify::Client.new
    listenbrainz_url = ListenBrainz::LISTENBRAINZ_URL
    now_playing = listenbrainz.get_now_playing(user: ENV.fetch("LISTENBRAINZ_USERNAME"))
    recent = T.let({}, T.nilable(T::Hash[String, Symbol]))

    if now_playing&.[]("listens").blank?
      recent = listenbrainz.get_recent_tracks(user: ENV.fetch("LISTENBRAINZ_USERNAME"), limit: 1)
      recent = recent&.[]("listens")&.first || {}
    else
      recent = now_playing&.[]("listens")&.first || {}
      is_now_playing = true
    end

    mbid_mapping = recent.dig("track_metadata", "mbid_mapping")
    additional_info = recent.dig("track_metadata", "additional_info")

    duration = additional_info&.dig("duration_ms").to_i
    duration = format_duration(duration)
    timestamp = recent["listened_at"].to_i
    elapsed_time = Time.zone.at(Time.zone.now - Time.zone.at(timestamp)).utc.strftime "%M:%S" if timestamp.positive?

    artist_mbid = mbid_mapping&.[]("artist_mbids")&.first || additional_info&.[]("artist_mbids")&.first
    artist_url = "#{ListenBrainz::LISTENBRAINZ_URL}/artist/#{artist_mbid}"
    artist_name = recent&.[]("track_metadata")&.[]("artist_name")

    album_mbid = mbid_mapping&.[]("release_mbid") || additional_info&.[]("release_mbid")
    relese_group_mbid = mbid_mapping&.[]("release_group_mbid") || additional_info&.[]("release_group_mbid")
    album_url = "#{listenbrainz_url}/release/#{album_mbid}" if album_mbid.present?
    album_url ||= "#{listenbrainz_url}/release-group/#{relese_group_mbid}" if relese_group_mbid.present?
    album_name = recent&.[]("track_metadata")&.[]("release_name")

    recording_mbid = mbid_mapping&.[]("recording_mbid") || additional_info&.[]("recording_mbid")
    recording_msid = mbid_mapping&.[]("recording_msid") || additional_info&.[]("recording_msid")
    recording_url = "#{listenbrainz_url}/recording/#{recording_mbid || recording_msid}"
    track_name = recent&.[]("track_metadata")&.[]("track_name")

    spotify_album_id = additional_info&.[]("spotify_album_id")
    album_art = if spotify_album_id
                  spotify.get_album_art(album_id: spotify_album_id&.split("/")&.pop)
                else
                  ListenBrainz.get_cover_art_url(track: recent, size: album_art_size)
                end

    criteria = []
    criteria << { recording_mbid: } if recording_mbid.present?
    criteria << { recording_msid: } if recording_msid.present?
    is_loved = ListenbrainzLovedTrack.or(*criteria).exists?

    @data = {
      track_name:,
      artist_name:,
      album_name:,
      timestamp:,
      elapsed_time:,
      duration:,
      album_art:,
      is_loved:,
      is_now_playing:,
      artist_url:,
      album_url:,
      recording_url:
    }
  end

  private
    def format_duration(duration_ms)
      return nil unless duration_ms&.positive?

      total_seconds = (duration_ms / 1000.0).round
      minutes, seconds = total_seconds.divmod(60)
      Kernel.format("%d:%02d", minutes, seconds)
    end
end
