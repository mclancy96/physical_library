# The phone registers (or removes) itself here from Account -> Reminders. See push_controller.js.
class PushSubscriptionsController < ApplicationController
  def create
    attrs = params.expect(subscription: [ :endpoint, { keys: %i[p256dh auth] } ])
    subscription = PushSubscription.find_or_initialize_by(endpoint: attrs[:endpoint])
    subscription.assign_attributes(member: current_member, p256dh: attrs.dig(:keys, :p256dh), auth: attrs.dig(:keys, :auth),
                                   user_agent: request.user_agent.to_s.truncate(255), failures_count: 0)
    if subscription.save
      render json: { ok: true, devices: current_member.push_subscriptions.count }, status: :created
    else
      render json: { ok: false, error: subscription.errors.full_messages.to_sentence }, status: :unprocessable_content
    end
  end

  def destroy
    current_member.push_subscriptions.where(endpoint: params[:endpoint]).destroy_all
    render json: { ok: true, devices: current_member.push_subscriptions.count }
  end

  # "Send a test notification" button.
  def test
    subscriptions = current_member.push_subscriptions.to_a
    return render(json: { ok: false, error: "No device is registered yet. Turn on reminders first." }, status: :unprocessable_content) if subscriptions.empty?

    sender = Push::Sender.new
    results = subscriptions.map { |s| sender.call(s, Reminders::Message.test(current_member)) }
    render json: { ok: results.include?(:sent), sent: results.count(:sent), failed: results.count { |r| r != :sent } }
  end
end
