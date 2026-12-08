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

  def safe_get(url, default: nil, max_retries: 2, retry_delay: 0.5, **options)
    attempts = 0
    log_tag = (is_a?(Module) ? name : self.class.name).to_s.yellow

    loop do
      attempts += 1
      begin
        response = T.unsafe(self).get(url, options)
        return response if response.success?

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
          sleep_with_backoff(retry_delay, attempts)
          next
        end

        Rails.logger.tagged("SafeHttp.safe_get".yellow, log_tag) do
          Rails.logger.warn("GET #{url} failed after #{attempts} attempts: #{e.class} - #{e.message}".red)
        end

        default
      end
    end
  end

  private
    def sleep_with_backoff(base_delay, attempt)
      # Exponential backoff (0.5s, 1.0s, 2.0s...) + small jitter to avoid thundering herds
      sleep((base_delay * (2**(attempt - 1))) + rand(0.0..0.2))
    end
end
