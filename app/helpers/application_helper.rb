# frozen_string_literal: true
# typed: true

module ApplicationHelper
  IMAGE_FILETYPES = %w[jpg jpeg gif png webp].freeze
  USER_AGENT = Rails.application.credentials.config[:USER_AGENT]
  HTTP_OPTIONS = {
    format: :plain,
    headers: {
      "Accept-Encoding": "br,gzip,deflate",
      "User-Agent": USER_AGENT
    },
    timeout: 30,
    open_timeout: 10
  }.freeze

  def cached_image_url_to_base64(url)
    image = nil
    return image if url.blank?
    return url if url.starts_with? "data:"

    filetype = Addressable::URI.parse(url).extname.remove(".")
    cache_hash = Digest::SHA256.hexdigest(url)

    img = Rails.cache.fetch("IMAGES/#{cache_hash}", expires_in: 6.months, skip_nil: true) do
      data = {}
      res = HTTParty.get(
        url,
        **HTTP_OPTIONS
      )
      break unless res.success?

      content_type_raw = res.headers&.content_type&.split(";")
      content_type = content_type_raw&.first&.strip
      ext = content_type&.split("/")&.map(&:strip)

      if ext[0] == "image" || IMAGE_FILETYPES.include?(filetype.presence || ext[1])
        data[:image] = res.body
        data[:ext] = ext[1]
      end

      break if data.blank?

      data
    end

    return image if img.blank?

    base64 = Base64.strict_encode64(img[:image]).gsub(/\s+/, "")
    "data:image/#{img[:ext]};base64,#{Rack::Utils.escape(base64)}"
  rescue StandardError
    nil
  end

  def vite_url_to_base64(url)
    image = nil
    ext = T.let(nil, T.untyped)
    return image if url.blank?

    cache_hash = Digest::SHA256.hexdigest(url)

    asset = Rails.cache.fetch("ASSETS/#{cache_hash}", skip_nil: true) do
      res = HTTParty.get(
        url,
        **HTTP_OPTIONS
      )
      break unless res.success?

      ext = res.headers&.content_type

      { data: res.body, ext: }
    end

    return url unless asset.present? && asset[:ext].present?

    base64 = Base64.strict_encode64(asset[:data]).gsub(/\s+/, "")
    "data:#{asset[:ext]};base64,#{Rack::Utils.escape(base64)}"
  rescue StandardError
    nil
  end

  def anilist_progress_text(activity)
    return if activity.blank?

    return activity["status"].capitalize if %w[completed rewatched].include? activity["status"].strip

    "#{activity['status'].capitalize} #{activity['progress'].to_s.split(' - ').last}"
  end
end
