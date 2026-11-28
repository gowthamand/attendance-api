module Api
  module V1
    class AttendanceRecordsController < ApplicationController
      def index
        render json: RedisDataStore.attendance_records(employee_id: params[:employee_id], work_date: params[:work_date])
      end

      def show
        render json: RedisDataStore.attendance_record(params[:id])
      end

      def create
        render json: RedisDataStore.create_attendance_record(attendance_record_params), status: :created
      end

      def update
        render json: RedisDataStore.update_attendance_record(params[:id], attendance_record_params)
      end

      def destroy
        RedisDataStore.delete_attendance_record(params[:id])
        head :no_content
      end

      def summary
        render json: RedisDataStore.attendance_summary(params[:work_date])
      end

      private

      def attendance_record_params
        params.require(:attendance_record).permit(:employee_id, :work_date, :check_in, :check_out, :status, :notes)
      end
    end
  end
end
