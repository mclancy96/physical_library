# First run: the first account becomes the admin.
class SetupsController < ApplicationController
  allow_unauthenticated_access
  skip_before_action :require_setup
  before_action { redirect_to root_path unless Member.setup_required? }
  layout "auth"

  def new
    @member = Member.new
  end

  def create
    @member = Member.new(params.expect(member: %i[name email password password_confirmation]).merge(admin: true))
    if params.dig(:member, :password).present? && @member.save
      start_new_session_for @member
      redirect_to root_path, notice: "Welcome, #{@member.name}! You're the admin."
    else
      @member.errors.add(:password, "can't be blank") if params.dig(:member, :password).blank?
      render :new, status: :unprocessable_content
    end
  end
end
