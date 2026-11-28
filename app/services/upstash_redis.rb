require "net/http"
require "json"

class UpstashRedis
  class << self
    def configured?
      rest_url.present? && rest_token.present?
    end

    def get(key)
      request(["GET", key])
    end

    def set(key, value)
      request(["SET", key, value.to_s])
    end

    def setex(key, ttl_seconds, value)
      request(["SET", key, value.to_s, "EX", ttl_seconds.to_i])
    end

    def del(key)
      request(["DEL", key])
    end

    private

    def request(command)
      return nil unless configured?

      uri = URI(rest_url)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      response = http.post(uri.path.presence || "/", command.to_json, headers)
      parsed = JSON.parse(response.body)
      parsed["result"]
    rescue StandardError => error
      Rails.logger.warn("Upstash Redis request failed: #{error.class}: #{error.message}")
      nil
    end

    def headers
      {
        "Authorization" => "Bearer #{rest_token}",
        "Content-Type" => "application/json"
      }
    end

    def rest_url
      ENV["UPSTASH_REDIS_REST_URL"]
    end

    def rest_token
      ENV["UPSTASH_REDIS_REST_TOKEN"]
    end
  end
end
