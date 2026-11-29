module Api
  module V1
    class UsersController < ApplicationController
      before_action :require_admin!, only: [:create, :update, :destroy]
      before_action :set_user, only: [:show, :update, :destroy]
      before_action :prevent_self_lockout!, only: [:update, :destroy]

      def index
        render json: RedisDataStore.users
      end

      def show
        render json: @user
      end

      def create
        render json: RedisDataStore.create_user(user_params), status: :created
      end

      def update
        render json: RedisDataStore.update_user(params[:id], user_params)
      end

      def destroy
        RedisDataStore.delete_user(params[:id])
        head :no_content
      end

      private

      def set_user
        @user = RedisDataStore.user(params[:id])
      end

      def prevent_self_lockout!
        return unless @user["id"].to_i == current_user["id"].to_i

        message =
          if action_name == "destroy"
            "You cannot delete your own account"
          elsif user_params.key?(:active) && !ActiveModel::Type::Boolean.new.cast(user_params[:active])
            "You cannot deactivate your own account"
          elsif user_params.key?(:role_id) && user_params[:role_id].to_i != @user["role_id"].to_i
            "You cannot change your own role"
          end

        render json: { error: message }, status: :unprocessable_entity if message
      end

      def user_params
        params.require(:user).permit(:first_name, :last_name, :email, :phone, :role_id, :employee_id, :active, :password, :password_confirmation)
      end
    end
  end
end
