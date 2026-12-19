# One phone or browser that agreed to receive notifications for a member. The endpoint is a URL at the browser
# maker's push service (Apple, Google, Mozilla, Microsoft); we post encrypted messages to it.
class PushSubscription < ApplicationRecord
  include Auditable

  # Only real push services. Without this, a signed-in member could make the server post to any address on the
  # network by registering it as their "endpoint".
  ALLOWED_HOSTS = %w[push.apple.com googleapis.com push.services.mozilla.com notify.windows.com].freeze
  MAX_FAILURES = 5

  belongs_to :member

  validates :endpoint, presence: true, uniqueness: true
  validates :p256dh, :auth, presence: true
  validate :endpoint_is_a_push_service

  def host
    URI.parse(endpoint).host.to_s.downcase
  rescue URI::InvalidURIError
    ""
  end

  def record_success! = update_columns(last_success_at: Time.current, failures_count: 0)

  # A few failures in a row (not a single hiccup) means the phone is gone; stop sending to it.
  def record_failure!
    increment!(:failures_count)
    destroy if failures_count >= MAX_FAILURES
  end

  private

  def endpoint_is_a_push_service
    return if endpoint.blank?
    uri = URI.parse(endpoint)
    ok = uri.scheme == "https" && ALLOWED_HOSTS.any? { |h| uri.host == h || uri.host.to_s.end_with?(".#{h}") }
    errors.add(:endpoint, "isn't a recognised push service") unless ok
  rescue URI::InvalidURIError
    errors.add(:endpoint, "isn't a valid URL")
  end
end
