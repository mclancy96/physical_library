# Your own name, email and password.
class AccountsController < ApplicationController
  def show
    @member = current_member
  end

  def update
    @member = current_member
    attrs = params.expect(member: %i[name email reading_goal reminder_time password password_confirmation])
    if attrs[:password].present? && !@member.authenticate(params[:current_password].to_s)
      @member.assign_attributes(attrs.except(:password, :password_confirmation))
      @member.errors.add(:base, "Current password is wrong")
      return render :show, status: :unprocessable_content
    end
    attrs = attrs.except(:password, :password_confirmation) if attrs[:password].blank?
    if @member.update(attrs)
      redirect_to account_path, notice: "Saved."
    else
      render :show, status: :unprocessable_content
    end
  end
end
