# frozen_string_literal: true
# typed: true

require "listen_brainz"

module ListenBrainzTracker
  extend ActiveSupport::Concern

  def fetch_listenbrainz_user_activity(album_art_size: 250)
    listenbrainz = ListenBrainz::Client.new
    listenbrainz_url = ListenBrainz::LISTENBRAINZ_URL

    now_playing_future = Concurrent::Promises.future do
      listenbrainz.get_now_playing(user: ENV.fetch("LISTENBRAINZ_USERNAME"))
    end
    recent_tracks_future = Concurrent::Promises.future do
      listenbrainz.get_recent_tracks(user: ENV.fetch("LISTENBRAINZ_USERNAME"), limit: 1)
    end

    now_playing, recent_tracks = Concurrent::Promises.zip(
      now_playing_future,
      recent_tracks_future
    ).value!

    recent = T.let({}, T.nilable(T::Hash[String, Symbol]))
    is_now_playing = T.let(false, T::Boolean)

    if now_playing&.[]("listens").blank?
      recent = recent_tracks&.[]("listens")&.first || {}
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

    is_loved_future = Concurrent::Promises.future do
      criteria = []
      criteria << { recording_mbid: } if recording_mbid.present?
      criteria << { recording_msid: } if recording_msid.present?

      if criteria.any?
        ListenbrainzLovedTrack.any_of(*criteria).exists?
      else
        false
      end
    end
    album_art_future = Concurrent::Promises.future do
      ListenBrainz.get_cover_art_url(track: recent, size: album_art_size)
    end

    is_loved, album_art = Concurrent::Promises.zip(
      is_loved_future,
      album_art_future
    ).value!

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
