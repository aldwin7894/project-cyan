# frozen_string_literal: true
# typed: true

module SafeHttp
  include Kernel

  NETWORK_ERRORS = [
    HTTParty::Error,
    Net::OpenTimeout,
    Net::ReadTimeout,
    SocketError,
    Errno::ECONNREFUSED,
    Errno::ECONNRESET,
    OpenSSL::SSL::SSLError
  ].freeze
  RETRYABLE_STATUSES = [429, 500, 502, 503, 504].freeze

  def safe_get(url, default: nil, max_retries: 2, retry_delay: 0.5, expected_content_type: "application/json",
               **options)
    attempts = 0
    log_tag = (is_a?(Module) ? name : self.class.name).to_s.yellow

    loop do
      attempts += 1
      begin
        response = T.unsafe(self).get(url, options)

        if response.success?
          return response if expected_content_type.nil? || valid_content_type?(response, expected_content_type)

          if attempts <= max_retries
            sleep_with_backoff(retry_delay, attempts)
            next
          end

          Rails.logger.tagged("SafeHttp.safe_get".yellow, log_tag) do
            Rails.logger.warn(
              "Unexpected Content-Type '#{response.content_type}' " \
              "(expected '#{expected_content_type}') for GET #{url} after #{attempts} attempts".yellow
            )
          end

          return default
        end

        if RETRYABLE_STATUSES.include?(response.code) && attempts <= max_retries
          sleep_with_backoff(retry_delay, attempts)
          next
        end

        Rails.logger.tagged("SafeHttp.safe_get".yellow, log_tag) do
          Rails.logger.warn("HTTP #{response.code} for GET #{url}".yellow)
        end

        return default
      rescue *NETWORK_ERRORS => e
        if attempts <= max_retries
          Rails.logger.tagged("SafeHttp.safe_get".yellow, log_tag) do
            Rails.logger.debug do
              "Attempt #{attempts} failed for GET #{url}: #{e.class} - #{e.message}, retrying...".yellow
            end
          end
          sleep_with_backoff(retry_delay, attempts)
          next
        end

        Rails.logger.tagged("SafeHttp.safe_get".yellow, log_tag) do
          Rails.logger.warn("GET #{url} failed after #{attempts} attempts: #{e.class} - #{e.message}".red)
        end

        return default
      end
    end
  end

  private
    def valid_content_type?(response, expected)
      actual = response.content_type.to_s.downcase
      return false if actual.empty?

      Array(expected).any? { |type| actual.include?(type.downcase) }
    end

    def sleep_with_backoff(base_delay, attempt)
      # Exponential backoff (0.5s, 1.0s, 2.0s...) + small jitter to avoid thundering herds
      sleep((base_delay * (2**(attempt - 1))) + rand(0.0..0.2))
    end
end
