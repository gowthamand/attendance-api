module Api
  module V1
    class PayrollsController < ApplicationController
      before_action :require_admin!

      def index
        render json: RedisDataStore.payrolls(
          employee_id: params[:employee_id],
          pay_period_start: params[:pay_period_start],
          pay_period_end: params[:pay_period_end],
          payment_status: params[:payment_status],
          payslip_status: params[:payslip_status]
        )
      end

      def show
        render json: RedisDataStore.payroll(params[:id])
      end

      def create
        render json: RedisDataStore.create_payroll(payroll_params), status: :created
      end

      def update
        render json: RedisDataStore.update_payroll(params[:id], payroll_params)
      end

      def destroy
        RedisDataStore.delete_payroll(params[:id])
        head :no_content
      end

      def payslip
        render json: RedisDataStore.payroll_payslip(params[:id])
      end

      private

      def payroll_params
        params.require(:payroll).permit(
          :employee_id,
          :pay_period_start,
          :pay_period_end,
          :pay_date,
          :currency,
          :payment_method,
          :payment_status,
          :transaction_reference,
          :bank_name,
          :bank_account_last4,
          :basic_salary,
          :allowances,
          :bonuses,
          :overtime_hours,
          :overtime_rate,
          :gross_pay,
          :tax_deduction,
          :provident_fund,
          :insurance_deduction,
          :other_deductions,
          :total_deductions,
          :net_pay,
          :payslip_number,
          :payslip_status,
          :payslip_generated_at,
          :payslip_url,
          :notes
        )
      end
    end
  end
end
