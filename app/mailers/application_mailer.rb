class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV.fetch("MAIL_FROM", "Millian Library <library@localhost>") }
  layout "mailer"
end
