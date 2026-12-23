# frozen_string_literal: true
# typed: true

class AnilistUserStatisticsSyncJob
  include Sidekiq::Job

  sidekiq_options retry: 10

  TAG = "[ANILIST STATS SYNC] ".yellow

  def perform
    user_id = ENV.fetch("ANILIST_USER_ID")
    response = AniList::Client.execute(AniList::UserStatisticsQuery, user_id:)
    user = response.data.user.to_h.deep_dup

    genres = user["statistics"]["anime"]["genres"]
    user["statistics"]["anime"]["genres"] = genres
      .map { |genre| genre.merge("weightedScore" => weighted_score(genre["meanScore"], genre["count"])) }
      .sort_by { |genre| genre["weightedScore"] }.reverse

    studios = user["statistics"]["anime"]["studios"]
    user["statistics"]["anime"]["studios"] = studios
      .map { |studio| studio.merge("weightedScore" => weighted_score(studio["meanScore"], studio["count"])) }
      .sort_by { |studio| studio["weightedScore"] }.reverse

    AnilistUserStatistic.new(user).upsert(replace: true)
    logger.info(TAG + "SYNCING DONE".green)
  end

  private
    def weighted_score(mean_score, count)
      count = count.to_i
      (mean_score.to_f * (count / (count + 10.0))).round(2)
    end
end
