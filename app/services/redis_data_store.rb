require "bcrypt"
require "bigdecimal"
require "date"
require "json"

class RedisDataStore
  DATA_KEY = "attendance:data:v1"
  ATTENDANCE_STATUSES = %w[present absent late on_leave].freeze
  LEAVE_STATUSES = %w[pending approved rejected cancelled].freeze
  PAYMENT_STATUSES = %w[draft pending paid failed cancelled].freeze
  PAYMENT_METHODS = %w[bank_transfer cash check upi card other].freeze
  PAYSLIP_STATUSES = %w[not_generated generated sent downloaded].freeze

  class Error < StandardError
    attr_reader :messages

    def initialize(messages)
      @messages = Array(messages)
      super(@messages.join(", "))
    end
  end

  class NotFound < Error; end
  class ValidationError < Error; end
  class ConfigurationError < Error; end

  class << self
    def bootstrap!
      data
      true
    end

    def authenticate_user(email, password)
      current = data
      user = current["users"].find { |record| record["email"] == normalize_email(email) && truthy?(record["active"]) }
      return nil unless user && password_matches?(user, password)

      serialize_user(user, current)
    end

    def user(id)
      current = data
      record = find_record(current, "users", id)
      serialize_user(record, current)
    end

    def users
      current = data
      current["users"].sort_by { |record| [record["first_name"].to_s, record["last_name"].to_s] }.map { |record| serialize_user(record, current) }
    end

    def create_user(attrs)
      with_data do |current|
        values = attributes(attrs, %w[first_name last_name email phone role_id employee_id active password password_confirmation])
        values["email"] = normalize_email(values["email"])
        validate_user!(current, values, nil, true)
        now = timestamp
        record = {
          "id" => next_id(current, "users"),
          "first_name" => values["first_name"].to_s.strip,
          "last_name" => values["last_name"].to_s.strip,
          "email" => values["email"],
          "phone" => blank_to_nil(values["phone"]),
          "role_id" => values["role_id"].to_i,
          "employee_id" => values["employee_id"].present? ? values["employee_id"].to_i : nil,
          "active" => cast_boolean(values.fetch("active", true)),
          "password_digest" => BCrypt::Password.create(values["password"].to_s),
          "created_at" => now,
          "updated_at" => now
        }
        current["users"] << record
        serialize_user(record, current)
      end
    end

    def update_user(id, attrs)
      with_data do |current|
        record = find_record(current, "users", id)
        values = attributes(attrs, %w[first_name last_name email phone role_id employee_id active password password_confirmation])
        values["email"] = normalize_email(values["email"]) if values.key?("email")
        merged = record.merge(values.reject { |key, value| key == "password_confirmation" || (key == "password" && value.blank?) })
        validate_user!(current, merged.merge("password_confirmation" => values["password_confirmation"]), record["id"], values.key?("password") && values["password"].present?)
        record.merge!(clean_user_values(merged))
        record["password_digest"] = BCrypt::Password.create(values["password"].to_s) if values["password"].present?
        record["updated_at"] = timestamp
        serialize_user(record, current)
      end
    end

    def delete_user(id)
      with_data do |current|
        record = find_record(current, "users", id)
        current["users"].delete(record)
        current["leave_requests"].delete_if { |leave_request| leave_request["user_id"].to_i == record["id"].to_i }
        true
      end
    end

    def role(id)
      current = data
      serialize_role(find_record(current, "roles", id), current)
    end

    def roles
      current = data
      current["roles"].sort_by { |record| record["name"].to_s }.map { |record| serialize_role(record, current) }
    end

    def create_role(attrs)
      with_data do |current|
        values = attributes(attrs, %w[name description active permission_ids])
        validate_role!(current, values, nil)
        now = timestamp
        record = {
          "id" => next_id(current, "roles"),
          "name" => values["name"].to_s.strip,
          "description" => blank_to_nil(values["description"]),
          "active" => cast_boolean(values.fetch("active", true)),
          "permission_ids" => normalize_ids(values["permission_ids"]),
          "created_at" => now,
          "updated_at" => now
        }
        current["roles"] << record
        serialize_role(record, current)
      end
    end

    def update_role(id, attrs)
      with_data do |current|
        record = find_record(current, "roles", id)
        values = attributes(attrs, %w[name description active permission_ids])
        merged = record.merge(values)
        validate_role!(current, merged, record["id"])
        record.merge!(clean_role_values(merged))
        record["updated_at"] = timestamp
        serialize_role(record, current)
      end
    end

    def delete_role(id)
      with_data do |current|
        record = find_record(current, "roles", id)
        raise ValidationError, "The Admin role cannot be deleted, renamed, or deactivated" if record["name"] == "Admin"
        raise ValidationError, "Role is assigned to users" if current["users"].any? { |user| user["role_id"].to_i == record["id"].to_i }

        current["roles"].delete(record)
        true
      end
    end

    def permission(id)
      find_record(data, "permissions", id)
    end

    def permissions
      data["permissions"].sort_by { |record| [record["resource"].to_s, record["action"].to_s] }
    end

    def create_permission(attrs)
      with_data do |current|
        values = attributes(attrs, %w[name resource action description])
        validate_permission!(current, values, nil)
        now = timestamp
        record = {
          "id" => next_id(current, "permissions"),
          "name" => values["name"].to_s.strip,
          "resource" => values["resource"].to_s.strip,
          "action" => values["action"].to_s.strip,
          "description" => blank_to_nil(values["description"]),
          "created_at" => now,
          "updated_at" => now
        }
        current["permissions"] << record
        record
      end
    end

    def update_permission(id, attrs)
      with_data do |current|
        record = find_record(current, "permissions", id)
        values = attributes(attrs, %w[name resource action description])
        merged = record.merge(values)
        validate_permission!(current, merged, record["id"])
        record.merge!(clean_permission_values(merged))
        record["updated_at"] = timestamp
        record
      end
    end

    def delete_permission(id)
      with_data do |current|
        record = find_record(current, "permissions", id)
        current["permissions"].delete(record)
        current["roles"].each { |role| role["permission_ids"] = normalize_ids(role["permission_ids"]) - [record["id"].to_i] }
        true
      end
    end

    def employee(id)
      find_record(data, "employees", id)
    end

    def employees
      data["employees"].sort_by { |record| [record["first_name"].to_s, record["last_name"].to_s] }
    end

    def create_employee(attrs)
      with_data do |current|
        values = attributes(attrs, %w[first_name last_name email department position active])
        values["email"] = normalize_email(values["email"])
        validate_employee!(current, values, nil)
        now = timestamp
        record = {
          "id" => next_id(current, "employees"),
          "first_name" => values["first_name"].to_s.strip,
          "last_name" => values["last_name"].to_s.strip,
          "email" => values["email"],
          "department" => blank_to_nil(values["department"]),
          "position" => blank_to_nil(values["position"]),
          "active" => cast_boolean(values.fetch("active", true)),
          "created_at" => now,
          "updated_at" => now
        }
        current["employees"] << record
        record
      end
    end

    def update_employee(id, attrs)
      with_data do |current|
        record = find_record(current, "employees", id)
        values = attributes(attrs, %w[first_name last_name email department position active])
        values["email"] = normalize_email(values["email"]) if values.key?("email")
        merged = record.merge(values)
        validate_employee!(current, merged, record["id"])
        record.merge!(clean_employee_values(merged))
        record["updated_at"] = timestamp
        record
      end
    end

    def delete_employee(id)
      with_data do |current|
        record = find_record(current, "employees", id)
        current["employees"].delete(record)
        current["attendance_records"].delete_if { |attendance_record| attendance_record["employee_id"].to_i == record["id"].to_i }
        current["payrolls"].delete_if { |payroll| payroll["employee_id"].to_i == record["id"].to_i }
        current["users"].each { |user| user["employee_id"] = nil if user["employee_id"].to_i == record["id"].to_i }
        true
      end
    end

    def attendance_record(id)
      current = data
      serialize_attendance_record(find_record(current, "attendance_records", id), current)
    end

    def attendance_records(filters = {})
      current = data
      records = current["attendance_records"]
      records = records.select { |record| record["employee_id"].to_i == filters[:employee_id].to_i } if filters[:employee_id].present?
      records = records.select { |record| record["work_date"].to_s == filters[:work_date].to_s } if filters[:work_date].present?
      records.sort_by { |record| [record["work_date"].to_s, record["check_in"].to_s] }.reverse.map { |record| serialize_attendance_record(record, current) }
    end

    def create_attendance_record(attrs)
      with_data do |current|
        values = attributes(attrs, %w[employee_id work_date check_in check_out status notes])
        validate_attendance_record!(current, values, nil)
        now = timestamp
        record = {
          "id" => next_id(current, "attendance_records"),
          "employee_id" => values["employee_id"].to_i,
          "work_date" => date_string(values["work_date"]),
          "check_in" => blank_to_nil(values["check_in"]),
          "check_out" => blank_to_nil(values["check_out"]),
          "status" => values["status"].presence || "present",
          "notes" => blank_to_nil(values["notes"]),
          "created_at" => now,
          "updated_at" => now
        }
        current["attendance_records"] << record
        serialize_attendance_record(record, current)
      end
    end

    def update_attendance_record(id, attrs)
      with_data do |current|
        record = find_record(current, "attendance_records", id)
        values = attributes(attrs, %w[employee_id work_date check_in check_out status notes])
        merged = record.merge(values)
        validate_attendance_record!(current, merged, record["id"])
        record.merge!(clean_attendance_values(merged))
        record["updated_at"] = timestamp
        serialize_attendance_record(record, current)
      end
    end

    def delete_attendance_record(id)
      with_data do |current|
        record = find_record(current, "attendance_records", id)
        current["attendance_records"].delete(record)
        true
      end
    end

    def attendance_summary(work_date)
      current = data
      selected_date = date_string(work_date.presence || Date.current)
      records = current["attendance_records"].select { |record| record["work_date"].to_s == selected_date }
      {
        work_date: selected_date,
        total_employees: current["employees"].length,
        present: records.count { |record| %w[present late].include?(record["status"].to_s) },
        absent: records.count { |record| record["status"].to_s == "absent" },
        late: records.count { |record| record["status"].to_s == "late" },
        on_leave: records.count { |record| record["status"].to_s == "on_leave" },
        total_records: records.length
      }
    end



    def portal_attendance_today(user)
      current = data
      employee = employee_for_user!(current, user)
      selected_date = date_string(Date.current)
      record = current["attendance_records"].find { |attendance_record| attendance_record["employee_id"].to_i == employee["id"].to_i && attendance_record["work_date"].to_s == selected_date }
      {
        "employee" => employee.slice("id", "first_name", "last_name", "email", "department", "position", "active"),
        "work_date" => selected_date,
        "attendance_record" => record ? serialize_attendance_record(record, current) : nil,
        "can_punch_in" => record.nil? || record["check_in"].blank?,
        "can_punch_out" => record.present? && record["check_in"].present? && record["check_out"].blank?
      }
    end

    def punch_attendance(user, attrs = {})
      with_data do |current|
        employee = employee_for_user!(current, user)
        values = attributes(attrs || {}, %w[punch_type notes])
        punch_type = values["punch_type"].presence
        raise ValidationError, "Punch type is invalid" if punch_type.present? && !%w[in out].include?(punch_type)

        selected_date = date_string(Date.current)
        now = timestamp
        current_time = time_string(Time.current)
        record = current["attendance_records"].find { |attendance_record| attendance_record["employee_id"].to_i == employee["id"].to_i && attendance_record["work_date"].to_s == selected_date }

        if record.nil?
          raise ValidationError, "Check in is required before check out" if punch_type == "out"

          record = {
            "id" => next_id(current, "attendance_records"),
            "employee_id" => employee["id"].to_i,
            "work_date" => selected_date,
            "check_in" => current_time,
            "check_out" => nil,
            "status" => "present",
            "notes" => blank_to_nil(values["notes"]),
            "created_at" => now,
            "updated_at" => now
          }
          validate_attendance_record!(current, record, nil)
          current["attendance_records"] << record
          actual_punch_type = "in"
        else
          actual_punch_type = punch_type.presence || (record["check_in"].blank? ? "in" : "out")
          if actual_punch_type == "in"
            raise ValidationError, "Check in already punched for today" if record["check_in"].present?

            merged = record.merge("check_in" => current_time)
          else
            raise ValidationError, "Check in is required before check out" if record["check_in"].blank?
            raise ValidationError, "Check out already punched for today" if record["check_out"].present?

            merged = record.merge("check_out" => current_time)
          end

          merged["notes"] = values["notes"] if values.key?("notes")
          validate_attendance_record!(current, merged, record["id"])
          record.merge!(clean_attendance_values(merged))
          record["updated_at"] = now
        end

        serialize_attendance_record(record, current).merge("punch_type" => actual_punch_type, "punched_at" => now)
      end
    end

    def payroll(id)
      current = data
      serialize_payroll(find_record(current, "payrolls", id), current)
    end

    def payroll_payslip(id)
      current = data
      record = find_record(current, "payrolls", id)
      serialized = serialize_payroll(record, current)
      {
        "payslip_number" => serialized["payslip_number"],
        "payslip_status" => serialized["payslip_status"],
        "payslip_generated_at" => serialized["payslip_generated_at"],
        "payslip_url" => serialized["payslip_url"],
        "employee" => serialized["employee"],
        "pay_period" => {
          "start" => serialized["pay_period_start"],
          "end" => serialized["pay_period_end"],
          "pay_date" => serialized["pay_date"]
        },
        "payment" => {
          "currency" => serialized["currency"],
          "method" => serialized["payment_method"],
          "status" => serialized["payment_status"],
          "transaction_reference" => serialized["transaction_reference"],
          "bank_name" => serialized["bank_name"],
          "bank_account_last4" => serialized["bank_account_last4"]
        },
        "earnings" => {
          "basic_salary" => serialized["basic_salary"],
          "allowances" => serialized["allowances"],
          "bonuses" => serialized["bonuses"],
          "overtime_hours" => serialized["overtime_hours"],
          "overtime_rate" => serialized["overtime_rate"],
          "overtime_pay" => serialized["overtime_pay"],
          "gross_pay" => serialized["gross_pay"]
        },
        "deductions" => {
          "tax_deduction" => serialized["tax_deduction"],
          "provident_fund" => serialized["provident_fund"],
          "insurance_deduction" => serialized["insurance_deduction"],
          "other_deductions" => serialized["other_deductions"],
          "total_deductions" => serialized["total_deductions"]
        },
        "net_pay" => serialized["net_pay"],
        "notes" => serialized["notes"]
      }
    end

    def payrolls(filters = {})
      current = data
      records = current["payrolls"]
      records = records.select { |record| record["employee_id"].to_i == filters[:employee_id].to_i } if filters[:employee_id].present?
      records = records.select { |record| record["pay_period_start"].to_s == filters[:pay_period_start].to_s } if filters[:pay_period_start].present?
      records = records.select { |record| record["pay_period_end"].to_s == filters[:pay_period_end].to_s } if filters[:pay_period_end].present?
      records = records.select { |record| record["payment_status"].to_s == filters[:payment_status].to_s } if filters[:payment_status].present?
      records = records.select { |record| record["payslip_status"].to_s == filters[:payslip_status].to_s } if filters[:payslip_status].present?
      records.sort_by { |record| [record["pay_period_end"].to_s, record["pay_date"].to_s] }.reverse.map { |record| serialize_payroll(record, current) }
    end

    def create_payroll(attrs)
      with_data do |current|
        values = payroll_attributes(attrs)
        validate_payroll!(current, values, nil)
        id = next_id(current, "payrolls")
        now = timestamp
        record = clean_payroll_values(values).merge(
          "id" => id,
          "payslip_number" => values["payslip_number"].presence || format("PAYSLIP-%06d", id),
          "created_at" => now,
          "updated_at" => now
        )
        current["payrolls"] << record
        serialize_payroll(record, current)
      end
    end

    def update_payroll(id, attrs)
      with_data do |current|
        record = find_record(current, "payrolls", id)
        values = payroll_attributes(attrs)
        merged = record.merge(values)
        validate_payroll!(current, merged, record["id"])
        record.merge!(clean_payroll_values(merged))
        record["payslip_number"] = merged["payslip_number"].presence || record["payslip_number"].presence || format("PAYSLIP-%06d", record["id"].to_i)
        record["updated_at"] = timestamp
        serialize_payroll(record, current)
      end
    end

    def delete_payroll(id)
      with_data do |current|
        record = find_record(current, "payrolls", id)
        current["payrolls"].delete(record)
        true
      end
    end

    def leave_request(id)
      current = data
      serialize_leave_request(find_record(current, "leave_requests", id), current)
    end

    def leave_requests
      current = data
      current["leave_requests"].sort_by { |record| record["created_at"].to_s }.reverse.map { |record| serialize_leave_request(record, current) }
    end

    def create_leave_request(attrs, user_id)
      with_data do |current|
        values = attributes(attrs, %w[start_date end_date leave_type reason status])
        values["user_id"] = user_id.to_i
        validate_leave_request!(current, values)
        now = timestamp
        record = {
          "id" => next_id(current, "leave_requests"),
          "user_id" => user_id.to_i,
          "start_date" => date_string(values["start_date"]),
          "end_date" => date_string(values["end_date"]),
          "leave_type" => values["leave_type"].to_s.strip,
          "reason" => values["reason"].to_s.strip,
          "status" => values["status"].presence || "pending",
          "created_at" => now,
          "updated_at" => now
        }
        current["leave_requests"] << record
        serialize_leave_request(record, current)
      end
    end

    def update_leave_request(id, attrs)
      with_data do |current|
        record = find_record(current, "leave_requests", id)
        values = attributes(attrs, %w[start_date end_date leave_type reason status])
        merged = record.merge(values)
        validate_leave_request!(current, merged)
        record.merge!(clean_leave_request_values(merged))
        record["updated_at"] = timestamp
        serialize_leave_request(record, current)
      end
    end

    def delete_leave_request(id)
      with_data do |current|
        record = find_record(current, "leave_requests", id)
        current["leave_requests"].delete(record)
        true
      end
    end

    private

    def data
      raise ConfigurationError, "Upstash Redis environment variables are required" unless UpstashRedis.configured?

      raw = UpstashRedis.get(DATA_KEY)
      if raw.present?
        parsed = JSON.parse(raw)
        save_data(parsed) if ensure_data_shape!(parsed)
        return parsed
      end

      seed_data.tap { |seeded| save_data(seeded) }
    end

    def with_data
      current = data
      result = yield current
      save_data(current)
      result
    end

    def save_data(current)
      result = UpstashRedis.set(DATA_KEY, JSON.generate(current))
      raise ConfigurationError, "Unable to save data to Redis" unless result == "OK"
    end

    def seed_data
      now = timestamp
      permissions = [
        { "id" => 1, "name" => "employees.read", "resource" => "employees", "action" => "read", "description" => "View employee records" },
        { "id" => 2, "name" => "employees.manage", "resource" => "employees", "action" => "manage", "description" => "Create and update employees" },
        { "id" => 3, "name" => "attendance.read", "resource" => "attendance", "action" => "read", "description" => "View attendance records" },
        { "id" => 4, "name" => "attendance.manage", "resource" => "attendance", "action" => "manage", "description" => "Create and update attendance" },
        { "id" => 5, "name" => "leave.read", "resource" => "leave", "action" => "read", "description" => "View leave requests" },
        { "id" => 6, "name" => "leave.manage", "resource" => "leave", "action" => "manage", "description" => "Create and update leave requests" },
        { "id" => 7, "name" => "users.read", "resource" => "users", "action" => "read", "description" => "View application users" },
        { "id" => 8, "name" => "users.manage", "resource" => "users", "action" => "manage", "description" => "Create and update users" },
        { "id" => 9, "name" => "roles.manage", "resource" => "roles", "action" => "manage", "description" => "Manage roles and permissions" },
        { "id" => 10, "name" => "payroll.read", "resource" => "payroll", "action" => "read", "description" => "View payroll and payslip records" },
        { "id" => 11, "name" => "payroll.manage", "resource" => "payroll", "action" => "manage", "description" => "Create and update payroll and payslip records" }
      ].map { |record| record.merge("created_at" => now, "updated_at" => now) }
      roles = [
        { "id" => 1, "name" => "Admin", "description" => "Full access to attendance and user administration", "active" => true, "permission_ids" => permissions.map { |permission| permission["id"] } },
        { "id" => 2, "name" => "Manager", "description" => "Manage employee attendance", "active" => true, "permission_ids" => permissions.select { |permission| %w[employees attendance leave].include?(permission["resource"]) }.map { |permission| permission["id"] } },
        { "id" => 3, "name" => "Viewer", "description" => "Read-only attendance access", "active" => true, "permission_ids" => permissions.select { |permission| %w[employees.read attendance.read leave.read].include?(permission["name"]) }.map { |permission| permission["id"] } },
        { "id" => 4, "name" => "Employee", "description" => "Employee self-service portal access", "active" => true, "permission_ids" => permissions.select { |permission| %w[attendance.read leave.read].include?(permission["name"]) }.map { |permission| permission["id"] } }
      ].map { |record| record.merge("created_at" => now, "updated_at" => now) }
      users = [
        { "id" => 1, "first_name" => "System", "last_name" => "Admin", "email" => "admin@example.com", "phone" => "9876543210", "role_id" => 1, "employee_id" => nil, "active" => true },
        { "id" => 2, "first_name" => "Attendance", "last_name" => "Manager", "email" => "manager@example.com", "phone" => "9876543211", "role_id" => 2, "employee_id" => nil, "active" => true },
        { "id" => 3, "first_name" => "Team", "last_name" => "Viewer", "email" => "viewer@example.com", "phone" => "9876543212", "role_id" => 3, "employee_id" => nil, "active" => true },
        { "id" => 4, "first_name" => "Anika", "last_name" => "Rao", "email" => "anika.rao@example.com", "phone" => "9876543213", "role_id" => 4, "employee_id" => 1, "active" => true },
        { "id" => 5, "first_name" => "Vikram", "last_name" => "Singh", "email" => "vikram.singh@example.com", "phone" => "9876543214", "role_id" => 4, "employee_id" => 2, "active" => true },
        { "id" => 6, "first_name" => "Meera", "last_name" => "Iyer", "email" => "meera.iyer@example.com", "phone" => "9876543215", "role_id" => 4, "employee_id" => 3, "active" => true }
      ].map { |record| record.merge("password_digest" => BCrypt::Password.create("password123"), "created_at" => now, "updated_at" => now) }
      employees = [
        { "id" => 1, "first_name" => "Anika", "last_name" => "Rao", "email" => "anika.rao@example.com", "department" => "Engineering", "position" => "Developer", "active" => true },
        { "id" => 2, "first_name" => "Vikram", "last_name" => "Singh", "email" => "vikram.singh@example.com", "department" => "Operations", "position" => "Manager", "active" => true },
        { "id" => 3, "first_name" => "Meera", "last_name" => "Iyer", "email" => "meera.iyer@example.com", "department" => "HR", "position" => "Coordinator", "active" => true }
      ].map { |record| record.merge("created_at" => now, "updated_at" => now) }
      today = date_string(Date.current)
      attendance_records = employees.each_with_index.map do |employee, index|
        {
          "id" => index + 1,
          "employee_id" => employee["id"],
          "work_date" => today,
          "check_in" => format("09:%02d", index * 10),
          "check_out" => "17:30",
          "status" => index == 1 ? "late" : "present",
          "notes" => "Seed attendance",
          "created_at" => now,
          "updated_at" => now
        }
      end
      payrolls = employees.each_with_index.map do |employee, index|
        basic_salary = [85_000, 72_500, 58_000][index]
        allowances = [12_000, 9_500, 7_500][index]
        bonuses = [5_000, 3_000, 2_000][index]
        overtime_hours = [4, 2, 0][index]
        overtime_rate = [800, 700, 600][index]
        tax_deduction = [9_000, 7_200, 5_400][index]
        provident_fund = [5_000, 4_200, 3_400][index]
        insurance_deduction = [1_500, 1_500, 1_200][index]
        other_deductions = [0, 500, 0][index]
        totals = payroll_totals(
          "basic_salary" => basic_salary,
          "allowances" => allowances,
          "bonuses" => bonuses,
          "overtime_hours" => overtime_hours,
          "overtime_rate" => overtime_rate,
          "tax_deduction" => tax_deduction,
          "provident_fund" => provident_fund,
          "insurance_deduction" => insurance_deduction,
          "other_deductions" => other_deductions
        )
        {
          "id" => index + 1,
          "employee_id" => employee["id"],
          "pay_period_start" => date_string(Date.current.beginning_of_month),
          "pay_period_end" => date_string(Date.current.end_of_month),
          "pay_date" => date_string(Date.current.end_of_month),
          "currency" => "INR",
          "payment_method" => "bank_transfer",
          "payment_status" => index.zero? ? "paid" : "pending",
          "transaction_reference" => index.zero? ? "TXN-SEED-001" : nil,
          "bank_name" => "Seed Bank",
          "bank_account_last4" => format("%04d", 1200 + index),
          "basic_salary" => money_value(basic_salary),
          "allowances" => money_value(allowances),
          "bonuses" => money_value(bonuses),
          "overtime_hours" => decimal_value(overtime_hours),
          "overtime_rate" => money_value(overtime_rate),
          "overtime_pay" => totals["overtime_pay"],
          "gross_pay" => totals["gross_pay"],
          "tax_deduction" => money_value(tax_deduction),
          "provident_fund" => money_value(provident_fund),
          "insurance_deduction" => money_value(insurance_deduction),
          "other_deductions" => money_value(other_deductions),
          "total_deductions" => totals["total_deductions"],
          "net_pay" => totals["net_pay"],
          "payslip_number" => format("PAYSLIP-%06d", index + 1),
          "payslip_status" => index.zero? ? "generated" : "not_generated",
          "payslip_generated_at" => index.zero? ? now : nil,
          "payslip_url" => nil,
          "notes" => "Seed payroll",
          "created_at" => now,
          "updated_at" => now
        }
      end
      leave_requests = users.each_with_index.map do |user, index|
        {
          "id" => index + 1,
          "user_id" => user["id"],
          "start_date" => date_string(Date.current + index.days),
          "end_date" => date_string(Date.current + (index + 1).days),
          "leave_type" => index.zero? ? "Casual" : "Sick",
          "reason" => "Seed leave request",
          "status" => "pending",
          "created_at" => now,
          "updated_at" => now
        }
      end
      {
        "meta" => {
          "permissions_next_id" => 12,
          "roles_next_id" => 5,
          "users_next_id" => 7,
          "employees_next_id" => 4,
          "attendance_records_next_id" => 4,
          "leave_requests_next_id" => 7,
          "payrolls_next_id" => 4
        },
        "permissions" => permissions,
        "roles" => roles,
        "users" => users,
        "employees" => employees,
        "attendance_records" => attendance_records,
        "leave_requests" => leave_requests,
        "payrolls" => payrolls
      }
    end

    def find_record(current, collection, id)
      current[collection].find { |record| record["id"].to_i == id.to_i } || raise(NotFound, "#{collection.singularize.humanize} not found")
    end

    def next_id(current, collection)
      key = "#{collection}_next_id"
      current["meta"][key] ||= current[collection].map { |record| record["id"].to_i }.max.to_i + 1
      current["meta"][key].tap { current["meta"][key] += 1 }
    end

    def ensure_data_shape!(current)
      changed = false
      current["meta"] ||= {}
      %w[permissions roles users employees attendance_records leave_requests payrolls].each do |collection|
        next if current[collection].is_a?(Array)

        current[collection] = []
        changed = true
      end
      %w[permissions roles users employees attendance_records leave_requests payrolls].each do |collection|
        key = "#{collection}_next_id"
        next if current["meta"][key].present?

        current["meta"][key] = current[collection].map { |record| record["id"].to_i }.max.to_i + 1
        changed = true
      end
      changed = true if ensure_permission!(current, "payroll.read", "payroll", "read", "View payroll and payslip records")
      changed = true if ensure_permission!(current, "payroll.manage", "payroll", "manage", "Create and update payroll and payslip records")
      changed = true if ensure_role!(current, "Employee", "Employee self-service portal access", %w[attendance.read leave.read])
      admin_role = current["roles"].find { |role| role["name"] == "Admin" }
      if admin_role
        permission_ids = current["permissions"].map { |permission| permission["id"].to_i }
        current_ids = normalize_ids(admin_role["permission_ids"])
        missing_ids = permission_ids - current_ids
        if missing_ids.any?
          admin_role["permission_ids"] = current_ids + missing_ids
          admin_role["updated_at"] = timestamp
          changed = true
        end
      end
      changed
    end

    def ensure_permission!(current, name, resource, action, description)
      return false if current["permissions"].any? { |permission| permission["name"] == name }

      now = timestamp
      current["permissions"] << {
        "id" => next_id(current, "permissions"),
        "name" => name,
        "resource" => resource,
        "action" => action,
        "description" => description,
        "created_at" => now,
        "updated_at" => now
      }
      true
    end


    def ensure_role!(current, name, description, permission_names)
      return false if current["roles"].any? { |role| role["name"] == name }

      now = timestamp
      permission_ids = current["permissions"].select { |permission| permission_names.include?(permission["name"]) }.map { |permission| permission["id"] }
      current["roles"] << {
        "id" => next_id(current, "roles"),
        "name" => name,
        "description" => description,
        "active" => true,
        "permission_ids" => permission_ids,
        "created_at" => now,
        "updated_at" => now
      }
      true
    end

    def attributes(attrs, allowed)
      source = attrs.to_h.each_with_object({}) { |(key, value), memo| memo[key.to_s] = value }
      allowed.each_with_object({}) { |key, memo| memo[key] = source[key] if source.key?(key) }
    end

    def validate_user!(current, values, existing_id, password_required)
      messages = []
      messages << "First name can't be blank" if values["first_name"].blank?
      messages << "Last name can't be blank" if values["last_name"].blank?
      messages << "Email can't be blank" if values["email"].blank?
      messages << "Role must exist" unless current["roles"].any? { |role| role["id"].to_i == values["role_id"].to_i }
      messages << "Employee must exist" if values["employee_id"].present? && !current["employees"].any? { |employee| employee["id"].to_i == values["employee_id"].to_i }
      messages << "Employee has already been assigned" if values["employee_id"].present? && current["users"].any? { |user| user["id"].to_i != existing_id.to_i && user["employee_id"].to_i == values["employee_id"].to_i }
      messages << "Email has already been taken" if values["email"].present? && current["users"].any? { |user| user["id"].to_i != existing_id.to_i && user["email"] == values["email"] }
      if password_required
        messages << "Password can't be blank" if values["password"].blank?
        messages << "Password confirmation doesn't match Password" if values["password"].to_s != values["password_confirmation"].to_s
      end
      raise ValidationError, messages if messages.any?
    end

    def validate_role!(current, values, existing_id)
      messages = []
      messages << "Name can't be blank" if values["name"].blank?
      messages << "Name has already been taken" if values["name"].present? && current["roles"].any? { |role| role["id"].to_i != existing_id.to_i && role["name"] == values["name"].to_s.strip }
      permission_ids = normalize_ids(values["permission_ids"])
      messages << "Permission ids are invalid" unless permission_ids.all? { |permission_id| current["permissions"].any? { |permission| permission["id"].to_i == permission_id.to_i } }
      raise ValidationError, messages if messages.any?
    end

    def validate_permission!(current, values, existing_id)
      messages = []
      messages << "Name can't be blank" if values["name"].blank?
      messages << "Resource can't be blank" if values["resource"].blank?
      messages << "Action can't be blank" if values["action"].blank?
      messages << "Name has already been taken" if values["name"].present? && current["permissions"].any? { |permission| permission["id"].to_i != existing_id.to_i && permission["name"] == values["name"].to_s.strip }
      messages << "Action has already been taken" if values["resource"].present? && values["action"].present? && current["permissions"].any? { |permission| permission["id"].to_i != existing_id.to_i && permission["resource"] == values["resource"].to_s.strip && permission["action"] == values["action"].to_s.strip }
      raise ValidationError, messages if messages.any?
    end

    def validate_employee!(current, values, existing_id)
      messages = []
      messages << "First name can't be blank" if values["first_name"].blank?
      messages << "Last name can't be blank" if values["last_name"].blank?
      messages << "Email can't be blank" if values["email"].blank?
      messages << "Email has already been taken" if values["email"].present? && current["employees"].any? { |employee| employee["id"].to_i != existing_id.to_i && employee["email"] == values["email"] }
      raise ValidationError, messages if messages.any?
    end

    def validate_attendance_record!(current, values, existing_id)
      messages = []
      messages << "Employee must exist" unless current["employees"].any? { |employee| employee["id"].to_i == values["employee_id"].to_i }
      messages << "Work date can't be blank" if values["work_date"].blank?
      messages << "Status is invalid" unless ATTENDANCE_STATUSES.include?((values["status"].presence || "present").to_s)
      messages << "Employee has already been taken" if values["employee_id"].present? && values["work_date"].present? && current["attendance_records"].any? { |record| record["id"].to_i != existing_id.to_i && record["employee_id"].to_i == values["employee_id"].to_i && record["work_date"].to_s == date_string(values["work_date"]) }
      messages << "Check out must be after check in" if time_minutes(values["check_in"]) && time_minutes(values["check_out"]) && time_minutes(values["check_out"]) < time_minutes(values["check_in"])
      raise ValidationError, messages if messages.any?
    end

    def validate_leave_request!(current, values)
      messages = []
      messages << "User must exist" unless current["users"].any? { |user| user["id"].to_i == values["user_id"].to_i }
      messages << "Start date can't be blank" if values["start_date"].blank?
      messages << "End date can't be blank" if values["end_date"].blank?
      messages << "Leave type can't be blank" if values["leave_type"].blank?
      messages << "Reason can't be blank" if values["reason"].blank?
      messages << "Status is invalid" unless LEAVE_STATUSES.include?((values["status"].presence || "pending").to_s)
      if values["start_date"].present? && values["end_date"].present? && Date.iso8601(date_string(values["end_date"])) < Date.iso8601(date_string(values["start_date"]))
        messages << "End date must be on or after start date"
      end
      raise ValidationError, messages if messages.any?
    end


    def payroll_attributes(attrs)
      attributes(attrs, %w[employee_id pay_period_start pay_period_end pay_date currency payment_method payment_status transaction_reference bank_name bank_account_last4 basic_salary allowances bonuses overtime_hours overtime_rate gross_pay tax_deduction provident_fund insurance_deduction other_deductions total_deductions net_pay payslip_number payslip_status payslip_generated_at payslip_url notes])
    end

    def validate_payroll!(current, values, existing_id)
      messages = []
      messages << "Employee must exist" unless current["employees"].any? { |employee| employee["id"].to_i == values["employee_id"].to_i }
      messages << "Pay period start can't be blank" if values["pay_period_start"].blank?
      messages << "Pay period start is invalid" if values["pay_period_start"].present? && !valid_date?(values["pay_period_start"])
      messages << "Pay period end can't be blank" if values["pay_period_end"].blank?
      messages << "Pay period end is invalid" if values["pay_period_end"].present? && !valid_date?(values["pay_period_end"])
      messages << "Pay date can't be blank" if values["pay_date"].blank?
      messages << "Pay date is invalid" if values["pay_date"].present? && !valid_date?(values["pay_date"])
      messages << "Currency can't be blank" if values["currency"].blank?
      messages << "Payment method is invalid" unless PAYMENT_METHODS.include?((values["payment_method"].presence || "bank_transfer").to_s)
      messages << "Payment status is invalid" unless PAYMENT_STATUSES.include?((values["payment_status"].presence || "pending").to_s)
      messages << "Payslip status is invalid" unless PAYSLIP_STATUSES.include?((values["payslip_status"].presence || "not_generated").to_s)
      if values["pay_period_start"].present? && values["pay_period_end"].present? && valid_date?(values["pay_period_start"]) && valid_date?(values["pay_period_end"]) && Date.iso8601(date_string(values["pay_period_end"])) < Date.iso8601(date_string(values["pay_period_start"]))
        messages << "Pay period end must be on or after pay period start"
      end
      if values["employee_id"].present? && values["pay_period_start"].present? && values["pay_period_end"].present?
        messages << "Employee payroll period has already been taken" if current["payrolls"].any? { |record| record["id"].to_i != existing_id.to_i && record["employee_id"].to_i == values["employee_id"].to_i && record["pay_period_start"].to_s == date_string(values["pay_period_start"]) && record["pay_period_end"].to_s == date_string(values["pay_period_end"]) }
      end
      if values["payslip_number"].present?
        messages << "Payslip number has already been taken" if current["payrolls"].any? { |record| record["id"].to_i != existing_id.to_i && record["payslip_number"].to_s == values["payslip_number"].to_s.strip }
      end
      messages << "Bank account last4 must be 4 digits" if values["bank_account_last4"].present? && !values["bank_account_last4"].to_s.match?(/\A\d{4}\z/)
      %w[basic_salary allowances bonuses overtime_hours overtime_rate gross_pay tax_deduction provident_fund insurance_deduction other_deductions total_deductions net_pay].each do |field|
        messages << "#{field.humanize} must be a number" if values[field].present? && !numeric?(values[field])
        messages << "#{field.humanize} must be greater than or equal to 0" if values[field].present? && numeric?(values[field]) && decimal_value(values[field]).negative?
      end
      messages << "Net pay must be greater than or equal to 0" if messages.empty? && payroll_totals(values)["net_pay"].negative?
      raise ValidationError, messages if messages.any?
    end

    def clean_user_values(values)
      values.slice("first_name", "last_name", "email", "phone", "role_id", "employee_id", "active").merge(
        "first_name" => values["first_name"].to_s.strip,
        "last_name" => values["last_name"].to_s.strip,
        "email" => normalize_email(values["email"]),
        "phone" => blank_to_nil(values["phone"]),
        "role_id" => values["role_id"].to_i,
        "employee_id" => values["employee_id"].present? ? values["employee_id"].to_i : nil,
        "active" => cast_boolean(values["active"])
      )
    end

    def clean_role_values(values)
      values.slice("name", "description", "active", "permission_ids").merge(
        "name" => values["name"].to_s.strip,
        "description" => blank_to_nil(values["description"]),
        "active" => cast_boolean(values["active"]),
        "permission_ids" => normalize_ids(values["permission_ids"])
      )
    end

    def clean_permission_values(values)
      values.slice("name", "resource", "action", "description").merge(
        "name" => values["name"].to_s.strip,
        "resource" => values["resource"].to_s.strip,
        "action" => values["action"].to_s.strip,
        "description" => blank_to_nil(values["description"])
      )
    end

    def clean_employee_values(values)
      values.slice("first_name", "last_name", "email", "department", "position", "active").merge(
        "first_name" => values["first_name"].to_s.strip,
        "last_name" => values["last_name"].to_s.strip,
        "email" => normalize_email(values["email"]),
        "department" => blank_to_nil(values["department"]),
        "position" => blank_to_nil(values["position"]),
        "active" => cast_boolean(values["active"])
      )
    end

    def clean_attendance_values(values)
      values.slice("employee_id", "work_date", "check_in", "check_out", "status", "notes").merge(
        "employee_id" => values["employee_id"].to_i,
        "work_date" => date_string(values["work_date"]),
        "check_in" => blank_to_nil(values["check_in"]),
        "check_out" => blank_to_nil(values["check_out"]),
        "status" => values["status"].presence || "present",
        "notes" => blank_to_nil(values["notes"])
      )
    end


    def clean_payroll_values(values)
      totals = payroll_totals(values)
      values.slice("employee_id", "pay_period_start", "pay_period_end", "pay_date", "currency", "payment_method", "payment_status", "transaction_reference", "bank_name", "bank_account_last4", "payslip_number", "payslip_status", "payslip_generated_at", "payslip_url", "notes").merge(
        "employee_id" => values["employee_id"].to_i,
        "pay_period_start" => date_string(values["pay_period_start"]),
        "pay_period_end" => date_string(values["pay_period_end"]),
        "pay_date" => date_string(values["pay_date"]),
        "currency" => values["currency"].presence || "INR",
        "payment_method" => values["payment_method"].presence || "bank_transfer",
        "payment_status" => values["payment_status"].presence || "pending",
        "transaction_reference" => blank_to_nil(values["transaction_reference"]),
        "bank_name" => blank_to_nil(values["bank_name"]),
        "bank_account_last4" => blank_to_nil(values["bank_account_last4"]),
        "basic_salary" => money_value(values["basic_salary"]),
        "allowances" => money_value(values["allowances"]),
        "bonuses" => money_value(values["bonuses"]),
        "overtime_hours" => decimal_value(values["overtime_hours"]),
        "overtime_rate" => money_value(values["overtime_rate"]),
        "overtime_pay" => totals["overtime_pay"],
        "gross_pay" => totals["gross_pay"],
        "tax_deduction" => money_value(values["tax_deduction"]),
        "provident_fund" => money_value(values["provident_fund"]),
        "insurance_deduction" => money_value(values["insurance_deduction"]),
        "other_deductions" => money_value(values["other_deductions"]),
        "total_deductions" => totals["total_deductions"],
        "net_pay" => totals["net_pay"],
        "payslip_number" => values["payslip_number"].present? ? values["payslip_number"].to_s.strip : nil,
        "payslip_status" => values["payslip_status"].presence || "not_generated",
        "payslip_generated_at" => blank_to_nil(values["payslip_generated_at"]),
        "payslip_url" => blank_to_nil(values["payslip_url"]),
        "notes" => blank_to_nil(values["notes"])
      )
    end

    def clean_leave_request_values(values)
      values.slice("start_date", "end_date", "leave_type", "reason", "status").merge(
        "start_date" => date_string(values["start_date"]),
        "end_date" => date_string(values["end_date"]),
        "leave_type" => values["leave_type"].to_s.strip,
        "reason" => values["reason"].to_s.strip,
        "status" => values["status"].presence || "pending"
      )
    end

    def serialize_user(record, current)
      role_record = current["roles"].find { |role| role["id"].to_i == record["role_id"].to_i }
      employee_record = current["employees"].find { |employee| employee["id"].to_i == record["employee_id"].to_i }
      record.slice("id", "first_name", "last_name", "email", "phone", "role_id", "employee_id", "active", "created_at", "updated_at").merge(
        "full_name" => [record["first_name"], record["last_name"]].join(" "),
        "role" => role_record ? serialize_role(role_record, current) : nil,
        "employee" => employee_record&.slice("id", "first_name", "last_name", "email", "department", "position", "active")
      )
    end

    def serialize_role(record, current)
      permission_ids = normalize_ids(record["permission_ids"])
      record.slice("id", "name", "description", "active", "created_at", "updated_at").merge(
        "permission_ids" => permission_ids,
        "permissions" => current["permissions"].select { |permission| permission_ids.include?(permission["id"].to_i) }
      )
    end

    def serialize_attendance_record(record, current)
      employee = current["employees"].find { |item| item["id"].to_i == record["employee_id"].to_i }
      record.merge(
        "employee" => employee&.slice("id", "first_name", "last_name", "email", "department", "position", "active"),
        "hours_worked" => hours_worked(record)
      )
    end


    def serialize_payroll(record, current)
      employee = current["employees"].find { |item| item["id"].to_i == record["employee_id"].to_i }
      record.merge(
        "employee" => employee&.slice("id", "first_name", "last_name", "email", "department", "position", "active")
      )
    end

    def serialize_leave_request(record, current)
      user_record = current["users"].find { |item| item["id"].to_i == record["user_id"].to_i }
      record.merge("user" => user_record ? serialize_user(user_record, current).slice("id", "first_name", "last_name", "email", "full_name") : nil)
    end


    def employee_for_user!(current, user)
      employee = nil
      employee = current["employees"].find { |record| record["id"].to_i == user["employee_id"].to_i } if user["employee_id"].present?
      employee ||= current["employees"].find { |record| normalize_email(record["email"]) == normalize_email(user["email"]) }
      raise NotFound, "Employee profile not found for current user" unless employee
      raise ValidationError, "Employee profile is inactive" unless truthy?(employee["active"])

      employee
    end

    def password_matches?(user, password)
      BCrypt::Password.new(user["password_digest"].to_s).is_password?(password.to_s)
    rescue BCrypt::Errors::InvalidHash
      false
    end

    def normalize_email(value)
      value.to_s.strip.downcase
    end

    def normalize_ids(value)
      Array(value).reject(&:blank?).map(&:to_i).uniq
    end

    def blank_to_nil(value)
      value.blank? ? nil : value
    end

    def cast_boolean(value)
      ![false, "false", "0", 0, nil].include?(value)
    end

    def truthy?(value)
      cast_boolean(value)
    end


    def payroll_totals(values)
      basic_salary = money_value(values["basic_salary"])
      allowances = money_value(values["allowances"])
      bonuses = money_value(values["bonuses"])
      overtime_hours = decimal_value(values["overtime_hours"])
      overtime_rate = money_value(values["overtime_rate"])
      overtime_pay = money_value(overtime_hours * overtime_rate)
      gross_pay = values["gross_pay"].present? ? money_value(values["gross_pay"]) : money_value(basic_salary + allowances + bonuses + overtime_pay)
      tax_deduction = money_value(values["tax_deduction"])
      provident_fund = money_value(values["provident_fund"])
      insurance_deduction = money_value(values["insurance_deduction"])
      other_deductions = money_value(values["other_deductions"])
      total_deductions = values["total_deductions"].present? ? money_value(values["total_deductions"]) : money_value(tax_deduction + provident_fund + insurance_deduction + other_deductions)
      net_pay = values["net_pay"].present? ? money_value(values["net_pay"]) : money_value(gross_pay - total_deductions)
      {
        "overtime_pay" => overtime_pay,
        "gross_pay" => gross_pay,
        "total_deductions" => total_deductions,
        "net_pay" => net_pay
      }
    end

    def money_value(value)
      decimal_value(value).round(2)
    end

    def decimal_value(value)
      return 0.0 if value.blank?

      BigDecimal(value.to_s).to_f
    rescue ArgumentError
      0.0
    end

    def numeric?(value)
      BigDecimal(value.to_s)
      true
    rescue ArgumentError
      false
    end

    def valid_date?(value)
      Date.iso8601(date_string(value))
      true
    rescue ArgumentError
      false
    end

    def timestamp
      Time.current.iso8601
    end

    def time_string(value)
      value.strftime("%H:%M")
    end

    def date_string(value)
      return nil if value.blank?
      return value.to_date.iso8601 if value.respond_to?(:to_date)

      Date.iso8601(value.to_s).iso8601
    rescue ArgumentError
      value.to_s
    end

    def time_minutes(value)
      return nil if value.blank?

      text = value.to_s
      if text.match?(/\A\d{1,2}:\d{2}/)
        hour, minute = text.split(":").first(2).map(&:to_i)
        (hour * 60) + minute
      else
        parsed = Time.zone.parse(text)
        (parsed.hour * 60) + parsed.min if parsed
      end
    rescue ArgumentError
      nil
    end

    def hours_worked(record)
      start_minutes = time_minutes(record["check_in"])
      end_minutes = time_minutes(record["check_out"])
      return nil unless start_minutes && end_minutes

      ((end_minutes - start_minutes) / 60.0).round(2)
    end
  end
end
