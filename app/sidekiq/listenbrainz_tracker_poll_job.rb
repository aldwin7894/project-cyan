# frozen_string_literal: true

class ListenbrainzTrackerPollJob
  include Sidekiq::Job
  include ListenBrainzTracker

  sidekiq_options queue: "high"

  TAG = "[LISTENBRAINZ TRACKER POLL] ".yellow

  def perform(*_args)
    fetch_listenbrainz_user_activity
    logger.info("#{TAG}Successfully fetched Listenbrainz user activity: #{@data.except(:album_art).to_json}")
  end
end
