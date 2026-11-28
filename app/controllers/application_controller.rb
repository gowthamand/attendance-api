require "digest"

class ApplicationController < ActionController::API
  SESSION_TTL = 12.hours

  rescue_from RedisDataStore::NotFound, with: :render_not_found
  rescue_from RedisDataStore::ValidationError, with: :render_unprocessable_entity
  rescue_from RedisDataStore::ConfigurationError, with: :render_service_unavailable

  before_action :authenticate_user!

  private

  def authenticate_user!
    return if current_user

    render json: { error: "Authentication required" }, status: :unauthorized
  end

  def current_user
    return @current_user if defined?(@current_user)

    token = bearer_token.to_s
    user_id = session_verifier.verified(token, purpose: :api_session)
    @current_user = user_id && active_session?(token, user_id) && RedisDataStore.user(user_id)
  rescue RedisDataStore::NotFound
    @current_user = nil
  end

  def bearer_token
    request.authorization.to_s[/\ABearer (.+)\z/, 1]
  end

  def issue_session_token(user, expires_at)
    token = session_verifier.generate(user["id"], expires_at: expires_at, purpose: :api_session)
    store_session_token(token, user, expires_at)
    token
  end

  def revoke_session_token(token)
    return if token.blank? || !UpstashRedis.configured?

    UpstashRedis.del(redis_session_key(token))
  end

  def store_session_token(token, user, expires_at)
    return unless UpstashRedis.configured?

    ttl_seconds = [(expires_at - Time.current).to_i, 1].max
    UpstashRedis.setex(redis_session_key(token), ttl_seconds, user["id"])
  end

  def active_session?(token, user_id)
    return true unless UpstashRedis.configured?

    UpstashRedis.get(redis_session_key(token)).to_i == user_id.to_i
  end

  def redis_session_key(token)
    "attendance:session:#{Digest::SHA256.hexdigest(token)}"
  end

  def session_verifier
    Rails.application.message_verifier(:api_session)
  end

  def admin?
    current_user&.dig("role", "name") == "Admin"
  end

  def require_admin!
    return if admin?

    render json: { error: "Admin access required" }, status: :forbidden
  end

  def render_not_found(error)
    render json: { error: error.message }, status: :not_found
  end

  def render_unprocessable_entity(error)
    render json: { errors: error.messages }, status: :unprocessable_entity
  end

  def render_service_unavailable(error)
    render json: { error: error.message }, status: :service_unavailable
  end
end
