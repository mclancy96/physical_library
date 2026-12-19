# Self sign-up, only when an admin has turned it on in Settings.
class RegistrationsController < ApplicationController
  allow_unauthenticated_access
  before_action { redirect_to new_session_path, alert: "Ask an admin to create an account for you." unless AppSetting.current.registration_open? }
  layout "auth"

  def new
    @member = Member.new
  end

  def create
    @member = Member.new(params.expect(member: %i[name email password password_confirmation]))
    if params.dig(:member, :password).present? && @member.save
      start_new_session_for @member
      redirect_to root_path, notice: "Welcome, #{@member.name}!"
    else
      @member.errors.add(:password, "can't be blank") if params.dig(:member, :password).blank?
      render :new, status: :unprocessable_content
    end
  end
end
