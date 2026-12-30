# frozen_string_literal: true

# Be sure to restart your server when you modify this file.

# Define an application-wide content security policy
# For further information see the following documentation
# https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Content-Security-Policy

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src      :self

    policy.base_uri         :self
    policy.form_action      :self
    policy.frame_ancestors  :self # Preventing ClickJacking

    policy.object_src       :none
    policy.script_src       :self, :blob,
                            "www.googletagmanager.com",
                            "static.cloudflareinsights.com",
                            "challenges.cloudflare.com",
                            "'sha256-n8EGvd+f0qUCWGy8Y7UVeKDrBiP6td4UjWKroJeastE='",
                            "'sha256-LJhEdH7TCH2my2ee+lO5zIarIZDL6/6YdK5o015X690='",
                            "'sha256-90ksYemlFvFJpYKBsZxwIGxFbyBQe949S8GhQ8herQI='"
    policy.style_src        :self,
                            "'sha256-9JJvcYqsjovNvMTFzSQT8HnqmafuZ7uDHwh90zF4JpE='"
    policy.style_src_attr   :unsafe_inline
    policy.connect_src      :self, :ws, :wss,
                            "cloudflareinsights.com",
                            "challenges.cloudflare.com",
                            "api.iconify.design",
                            "api2.iconify.design",
                            "analytics.google.com",
                            "stats.g.doubleclick.net"
    policy.img_src          :self, :https, :data
    policy.font_src         :self, :data
    policy.frame_src        :self,
                            "challenges.cloudflare.com"
    policy.media_src        :self
    policy.manifest_src     :self
    policy.worker_src       :self

    if Rails.env.development? || Rails.env.test?
      policy.connect_src(*policy.connect_src, :http)
      policy.script_src(*policy.script_src, :http, :unsafe_inline, :unsafe_eval)
      policy.img_src(*policy.img_src, :http)
      policy.style_src(*policy.style_src, :http)
    else
      # Ensure that all requests will be sent over HTTPS with no fallback to HTTP.
      policy.upgrade_insecure_requests true
    end

    #     # Specify URI for violation reports
    #     # policy.report_uri "/csp-violation-report-endpoint"
  end

  # Generate session nonces for permitted importmap and inline scripts
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w(script-src style-src)


  # Report CSP violations to a specified URI. See:
  # https://developer.mozilla.org/en-US/docs/Web/HTTP/Headers/Content-Security-Policy-Report-Only
  config.content_security_policy_report_only = false
end
