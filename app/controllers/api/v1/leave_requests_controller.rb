module Api
  module V1
    class LeaveRequestsController < ApplicationController
      before_action :set_leave_request, only: [:show, :update, :destroy]
      before_action :require_owner_or_admin!, only: [:update, :destroy]

      def index
        render json: RedisDataStore.leave_requests
      end

      def show
        render json: @leave_request
      end

      def create
        render json: RedisDataStore.create_leave_request(leave_request_params, current_user["id"]), status: :created
      end

      def update
        render json: RedisDataStore.update_leave_request(params[:id], leave_request_params)
      end

      def destroy
        RedisDataStore.delete_leave_request(params[:id])
        head :no_content
      end

      private

      def set_leave_request
        @leave_request = RedisDataStore.leave_request(params[:id])
      end

      def require_owner_or_admin!
        return if admin? || @leave_request["user_id"].to_i == current_user["id"].to_i

        render json: { error: "Not allowed to change this leave request" }, status: :forbidden
      end

      def leave_request_params
        params.require(:leave_request).permit(:user_id, :start_date, :end_date, :leave_type, :reason, :status)
      end
    end
  end
end
