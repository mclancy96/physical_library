# Loads the Dewey Decimal classification used for shelf codes. Safe to run again.
if DeweyCode.count < 1000
  now = Time.current
  rows = YAML.load_file(Rails.root.join("db/seeds/dewey_summaries.yml")).map do |code, description|
    { code: code, level: code.end_with?("00") ? 1 : 2, description: description, created_at: now, updated_at: now }
  end
  rows += (0..999).map { |n| format("%03d", n) }.map { |c| { code: c, level: 3, description: nil, created_at: now, updated_at: now } }
  rows.uniq! { |r| r[:code] } # "800" is a class, not a section
  rows += JSON.parse(Rails.root.join("db/seeds/dewey_codes.json").read).filter_map do |d|
    next if d["code"].blank? || d["level"].to_i < 4
    { code: d["code"].to_s, level: d["level"].to_i, description: d["description"].to_s.strip.presence, created_at: now, updated_at: now }
  end
  rows.uniq { |r| r[:code] }.each_slice(2000) { |slice| DeweyCode.insert_all(slice, unique_by: :code) }
  puts "Loaded #{DeweyCode.count} Dewey codes"
end
AppSetting.current
