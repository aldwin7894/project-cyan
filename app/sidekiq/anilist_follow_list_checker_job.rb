# frozen_string_literal: true
# typed: true

require "ani_list"

class AnilistFollowListCheckerJob
  include Sidekiq::Job

  sidekiq_options retry: 3,
    queue: "default",
    lock: :until_and_while_executing,
    lock_args_method: ->(args) { [args.first, args.second] },
    on_conflict: {
      client: :log,
      server: :reject
    }
  sidekiq_retry_in do |count|
    5.minutes * (count + 1)
  end
  sidekiq_retries_exhausted do |job, error|
    user = AnilistUser.find(job["args"].first)

    last_known_error = case error
                       when Graphlient::Errors::ServerError
                         "#{error.status_code} - #{error.inner_exception} - #{error.response}"
                       else
                         "#{error.class} - #{error.message} - #{error.backtrace.join("\n")}"
                       end

    user.last_known_error = last_known_error
    user.sync_in_progress = false
    user.save

    Rails.cache.write("ANILIST/FOLLOW_CHECKER_CD/#{user.remote_ip}", nil) if user.remote_ip.present?
  end

  TAG = "[ANILIST FOLLOW CHECKER] ".yellow

  def perform(id, sync_time, page = 1, fetch_followers = true, fetch_following = true) # rubocop:disable Style/OptionalBooleanParameter
    parsed_sync_time = Time.iso8601(sync_time).utc
    user = AnilistUser.find(id)
    safe_username = T.let("[#{user.username.to_s.gsub(/[\r\n]/, ' ')}] ", String)
    username = safe_username.blue

    logger.info(TAG + username + "FETCHING FOLLOW LIST: PAGE #{page.to_i}".green)
    response = AniList::Client.execute(AniList::UserFollowListQuery, user_id: user._id, page:, fetch_followers:,
      fetch_following:)

    followers_page = response&.data&.followers_page
    followers_page_info = followers_page&.page_info
    followers_last_page = followers_page_info&.last_page.to_i
    following_page = response&.data&.following_page
    following_page_info = following_page&.page_info
    following_last_page = following_page_info&.last_page.to_i

    follower_ops = (followers_page&.followers || []).map(&:name).map do |username|
      {
        update_one: {
          filter: {
            anilist_user_id: user.id,
            username:
          },
          update: {
            "$set" => {
              updated_at: parsed_sync_time
            },
            "$setOnInsert" => {
              created_at: parsed_sync_time
            }
          },
          upsert: true
        }
      }
    end
    following_ops = (following_page&.following || []).map(&:name).map do |username|
      {
        update_one: {
          filter: {
            anilist_user_id: user.id,
            username:
          },
          update: {
            "$set" => {
              updated_at: parsed_sync_time
            },
            "$setOnInsert" => {
              created_at: parsed_sync_time
            }
          },
          upsert: true
        }
      }
    end

    AnilistUserFollower.collection.bulk_write(follower_ops, ordered: false) if follower_ops.any?
    AnilistUserFollowing.collection.bulk_write(following_ops, ordered: false) if following_ops.any?

    last_page = [followers_last_page, following_last_page, 1].max
    user.sync_total_pages = last_page
    user.sync_current_page = page

    fetch_followers = followers_page_info&.has_next_page? || false
    fetch_following = following_page_info&.has_next_page? || false
    page += 1

    if fetch_followers || fetch_following
      self.class.perform_in(5.seconds, id, sync_time, page, fetch_followers, fetch_following)
    else
      AnilistUserFollower.where(
        anilist_user_id: user.id,
        update_at: {
          "$lt" => parsed_sync_time
        }
      ).delete_all
      AnilistUserFollowing.where(
        anilist_user_id: user.id,
        updated_at: {
          "$lt": parsed_sync_time
        }
      ).delete_all

      logger.info(TAG + safe_username.blue + "FETCHING DONE".green)
      user.last_known_error = nil
      user.sync_in_progress = false
    end
  rescue Graphlient::Errors::ServerError, Graphlient::Errors::FaradayServerError => e
    su = (safe_username || "").blue
    case e.status_code
    when 404
      logger.info(TAG + su + "NOT FOUND OR HAS A PRIVATE PROFILE".red)
      user.sync_in_progress = false
    when 429
      logger.error(TAG + su + "RATE LIMITED, WILL BE RETRIED".red)
      throw e
    when 400
      sanitized_response = e.response.to_s.gsub(/[\r\n]/, " ")
      logger.error(TAG + su + "BAD REQUEST, WILL NOT BE RETRIED: #{sanitized_response}".red)
      user.last_known_error = "#{e.status_code} - #{e.inner_exception} - #{sanitized_response}"
      user.sync_in_progress = false
    else
      sanitized_response = e.response.to_s.gsub(/[\r\n]/, " ")
      logger.error(TAG + su + "AN UNEXPECTED ERROR OCCURRED: " \
                              "#{e.status_code} - #{e.inner_exception} - #{sanitized_response}".red)
      throw e
    end
  rescue StandardError => e
    su = (safe_username || "").blue
    sanitized_message = e.message.gsub(/[\r\n]/, " ")
    sanitized_backtrace = e.backtrace&.join(" ")&.gsub(/[\r\n]/, " ")
    logger.error(TAG + su + "AN UNEXPECTED ERROR OCCURRED: #{sanitized_message} - #{sanitized_backtrace}".red)
    throw e
  ensure
    user.save
  end
end
