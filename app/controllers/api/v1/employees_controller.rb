module Api
  module V1
    class EmployeesController < ApplicationController
      def index
        render json: RedisDataStore.employees
      end

      def show
        render json: RedisDataStore.employee(params[:id])
      end

      def create
        render json: RedisDataStore.create_employee(employee_params), status: :created
      end

      def update
        render json: RedisDataStore.update_employee(params[:id], employee_params)
      end

      def destroy
        RedisDataStore.delete_employee(params[:id])
        head :no_content
      end

      private

      def employee_params
        params.require(:employee).permit(:first_name, :last_name, :email, :department, :position, :active)
      end
    end
  end
end
