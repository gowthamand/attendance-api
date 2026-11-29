module Api
  module V1
    module Portal
      class AttendanceController < ApplicationController
        def today
          render json: RedisDataStore.portal_attendance_today(current_user)
        end

        def punch
          render json: RedisDataStore.punch_attendance(current_user, punch_params)
        end

        private

        def punch_params
          params.permit(:punch_type, :notes)
        end
      end
    end
  end
end
