module Api
  module V1
    class RolesController < ApplicationController
      before_action :require_admin!, only: [:create, :update, :destroy]
      before_action :set_role, only: [:update, :destroy]
      before_action :protect_admin_role!, only: [:update, :destroy]

      def index
        render json: RedisDataStore.roles
      end

      def show
        render json: RedisDataStore.role(params[:id])
      end

      def create
        render json: RedisDataStore.create_role(role_params), status: :created
      end

      def update
        render json: RedisDataStore.update_role(params[:id], role_params)
      end

      def destroy
        RedisDataStore.delete_role(params[:id])
        head :no_content
      end

      private

      def set_role
        @role = RedisDataStore.role(params[:id])
      end

      def protect_admin_role!
        return unless @role["name"] == "Admin"

        unless action_name == "destroy"
          renamed = role_params.key?(:name) && role_params[:name] != "Admin"
          deactivated = role_params.key?(:active) && !ActiveModel::Type::Boolean.new.cast(role_params[:active])
          return unless renamed || deactivated
        end

        render json: { error: "The Admin role cannot be deleted, renamed, or deactivated" }, status: :unprocessable_entity
      end

      def role_params
        params.require(:role).permit(:name, :description, :active, permission_ids: [])
      end
    end
  end
end
