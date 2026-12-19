module Push
  # The VAPID key pair that proves to Apple/Google/Mozilla that pushes come from this server. Generated once and
  # kept next to the database (storage/vapid_keys.json), so no setup is needed and the keys survive updates.
  # Set VAPID_PUBLIC_KEY and VAPID_PRIVATE_KEY to supply your own instead.
  # Changing the keys makes every existing subscription useless, so phones would need to turn reminders on again.
  class Keys
    Pair = Struct.new(:public_key, :private_key)

    def self.pair
      @pair ||= from_env || from_file
    end

    def self.reset! = @pair = nil

    def self.path = Pathname.new(ENV.fetch("VAPID_KEYS_FILE") { Rails.root.join("storage", "vapid_keys.json").to_s })

    def self.from_env
      pub, priv = ENV["VAPID_PUBLIC_KEY"], ENV["VAPID_PRIVATE_KEY"]
      Pair.new(pub, priv) if pub.present? && priv.present?
    end

    def self.from_file
      if path.exist?
        data = JSON.parse(path.read)
        return Pair.new(data.fetch("public_key"), data.fetch("private_key"))
      end
      key = WebPush.generate_key
      path.dirname.mkpath
      path.write(JSON.pretty_generate(public_key: key.public_key, private_key: key.private_key))
      path.chmod(0o600)
      Pair.new(key.public_key, key.private_key)
    end
  end
end
