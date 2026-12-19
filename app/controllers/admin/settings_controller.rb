class Admin::SettingsController < ApplicationController
  before_action :require_admin

  def show
    @settings = AppSetting.current
  end

  def update
    @settings = AppSetting.current
    if @settings.update(params.expect(app_setting: %i[registration_open loan_days reservation_days max_borrowings max_reservations]))
      redirect_to admin_settings_path, notice: "Settings saved."
    else
      render :show, status: :unprocessable_content
    end
  end
end
