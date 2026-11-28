module Api
  module V1
    class SessionsController < ApplicationController
      skip_before_action :authenticate_user!, only: :create

      def create
        user = RedisDataStore.authenticate_user(params[:email], params[:password])

        if user
          expires_at = SESSION_TTL.from_now
          render json: {
            token: issue_session_token(user, expires_at),
            expires_at: expires_at.iso8601,
            user: user
          }
        else
          render json: { error: "Invalid email or password" }, status: :unauthorized
        end
      end

      def show
        render json: current_user
      end

      def destroy
        revoke_session_token(bearer_token.to_s)
        head :no_content
      end
    end
  end
end
