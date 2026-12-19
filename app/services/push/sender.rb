module Push
  # Sends one notification to one subscription. Returns :sent, :gone (the phone unsubscribed, so we deleted it)
  # or :failed. Never raises for a push-service problem, so one dead phone can't stop the others.
  class Sender
    # Contact for the push services if they ever need to reach the sender. Deliberately generic: no personal
    # details go to Apple or Google. Set VAPID_SUBJECT (a mailto: or https: URL) to use your own.
    SUBJECT = ENV.fetch("VAPID_SUBJECT", "mailto:admin@example.com")

    def initialize(client: WebPush, keys: Keys.pair, timeout: 8)
      @client, @keys, @timeout = client, keys, timeout
    end

    def call(subscription, payload)
      @client.payload_send(
        message: payload.to_json, endpoint: subscription.endpoint, p256dh: subscription.p256dh, auth: subscription.auth,
        ttl: 6.hours.to_i, urgency: "normal", open_timeout: @timeout, read_timeout: @timeout,
        vapid: { subject: SUBJECT, public_key: @keys.public_key, private_key: @keys.private_key }
      )
      subscription.record_success!
      :sent
    rescue WebPush::ExpiredSubscription, WebPush::InvalidSubscription
      subscription.destroy
      :gone
    rescue StandardError => e
      Rails.logger.warn("[push] #{subscription.host}: #{e.class}: #{e.message.to_s.truncate(200)}")
      subscription.record_failure!
      :failed
    end
  end
end
