class PasswordsMailer < ApplicationMailer
  # base_url comes from the request, so links work with whatever address you use for the NAS.
  def reset(member, base_url:)
    @member = member
    @url = "#{base_url}#{Rails.application.routes.url_helpers.edit_password_path(member.password_reset_token)}"
    mail subject: "Reset your Millian Library password", to: member.email
  end
end
