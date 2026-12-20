require "rails_helper"
require "zip"

# SQLite won't copy a database from inside the connection's own open transaction, so these examples run for real
# (committed) and clean up after themselves.
RSpec.describe "Downloading a backup", type: :request do
  self.use_transactional_tests = false

  after do
    connection = ActiveRecord::Base.connection
    connection.disable_referential_integrity do
      (connection.tables - %w[schema_migrations ar_internal_metadata]).each { |t| connection.execute("DELETE FROM #{connection.quote_table_name(t)}") }
    end
    FileUtils.rm_rf(Rails.root.join("tmp/storage"))
  end

  def entries(body)
    dir = Dir.mktmpdir
    path = File.join(dir, "backup.zip")
    File.binwrite(path, body)
    Zip::File.open(path) { |zip| zip.each_with_object({}) { |e, h| h[e.name] = e.get_input_stream.read } }
  end

  it "gives an admin one zip with the database and the covers" do
    admin = create(:member, :admin)
    book = create(:book, title: "Dune")
    book.cover_image.attach(io: StringIO.new("fake image bytes"), filename: "cover.jpg", content_type: "image/jpeg")
    sign_in admin

    post admin_backup_path, headers: ua
    expect(response).to have_http_status(:ok)
    expect(response.headers["Content-Disposition"]).to match(/attachment; filename="library-backup-\d{4}-\d\d-\d\d\.zip"/)

    files = entries(response.body)
    expect(files.keys).to include("README.txt", "production.sqlite3")
    key = book.cover_image.blob.key
    expect(files["storage/#{key[0, 2]}/#{key[2, 2]}/#{key}"]).to eq("fake image bytes")

    path = File.join(Dir.mktmpdir, "restored.sqlite3")
    File.binwrite(path, files["production.sqlite3"])
    db = SQLite3::Database.new(path, readonly: true)
    expect(db.get_first_value("PRAGMA integrity_check")).to eq("ok")
    expect(db.get_first_value("SELECT title FROM books")).to eq("Dune")
    expect(db.get_first_value("SELECT COUNT(*) FROM members")).to eq(1)
    db.close
  end

  it "refuses a non-admin" do
    sign_in create(:member)
    post admin_backup_path, headers: ua
    expect(response.headers["Content-Type"].to_s).not_to include("zip")
    expect(response).to redirect_to(root_path)
  end

  it "says so, instead of handing over an empty file, when the database stays busy" do
    sign_in create(:member, :admin)
    stub_const("LibraryBackup::PAUSE", 0)
    stub_const("LibraryBackup::RETRIES", 0)
    allow_any_instance_of(SQLite3::Backup).to receive(:step).and_return(SQLite3::Constants::ErrorCode::BUSY)
    post admin_backup_path, headers: ua
    expect(response).to redirect_to(admin_imports_path)
    expect(flash[:alert]).to include("busy")
  end
end
