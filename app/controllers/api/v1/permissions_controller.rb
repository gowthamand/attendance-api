module Api
  module V1
    class PermissionsController < ApplicationController
      before_action :require_admin!, only: [:create, :update, :destroy]

      def index
        render json: RedisDataStore.permissions
      end

      def show
        render json: RedisDataStore.permission(params[:id])
      end

      def create
        render json: RedisDataStore.create_permission(permission_params), status: :created
      end

      def update
        render json: RedisDataStore.update_permission(params[:id], permission_params)
      end

      def destroy
        RedisDataStore.delete_permission(params[:id])
        head :no_content
      end

      private

      def permission_params
        params.require(:permission).permit(:name, :resource, :action, :description)
      end
    end
  end
end
