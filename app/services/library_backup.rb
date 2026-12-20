require "tempfile"
require "zip"

# Everything worth keeping as one zip: a consistent copy of the database (made with SQLite's own backup API, so it is safe
# while the app is running) and the cover images, which live outside the database as files.
#
# SQLite reports "busy" with a status code, not an error, so a careless backup can quietly produce an empty file. The
# database copy here retries while it is busy and is checked before it goes in the zip.
class LibraryBackup
  class Error < StandardError; end

  RETRIES = 25
  PAUSE = 0.2
  BUSY = [ SQLite3::Constants::ErrorCode::BUSY, SQLite3::Constants::ErrorCode::LOCKED ].freeze
  DATABASE_ENTRY = "production.sqlite3".freeze

  Result = Struct.new(:data, :covers, :missing_covers)

  def self.filename(date = Date.current) = "library-backup-#{date.iso8601}.zip"

  # The zip's bytes, with how many cover files went in and how many couldn't be found.
  def self.build
    Dir.mktmpdir("library-backup") do |dir|
      database_path = File.join(dir, DATABASE_ENTRY)
      snapshot_into(database_path)

      zip_path = File.join(dir, "backup.zip")
      covers = 0
      missing = 0
      Zip::File.open(zip_path, create: true) do |zip|
        zip.get_output_stream("README.txt") { |f| f.write(readme) }
        zip.add(DATABASE_ENTRY, database_path)
        each_cover_file do |blob, path|
          if path && File.file?(path)
            zip.add("storage/#{blob_entry(blob)}", path)
            covers += 1
          else
            missing += 1
          end
        end
      end
      Result.new(File.binread(zip_path), covers, missing)
    end
  end

  def self.snapshot_into(path)
    destination = SQLite3::Database.new(path)
    copy_into(destination)
    unless destination.get_first_value("PRAGMA integrity_check") == "ok" && destination.get_first_value("SELECT COUNT(*) FROM sqlite_master").positive?
      raise Error, "The backup didn't pass its check, so it wasn't downloaded."
    end
  ensure
    destination&.close
  end

  def self.copy_into(destination)
    backup = SQLite3::Backup.new(destination, "main", ActiveRecord::Base.connection.raw_connection, "main")
    attempts = 0
    loop do
      code = backup.step(-1)
      break if code == SQLite3::Constants::ErrorCode::DONE
      attempts += 1
      raise Error, "The database is busy right now. Try the backup again in a moment." if BUSY.exclude?(code) || attempts > RETRIES
      sleep PAUSE
    end
  ensure
    backup&.finish
  end

  # Disk storage keeps a file at <first 2 of key>/<next 2>/<key>; the zip keeps the same layout so restoring is a copy.
  def self.each_cover_file
    service = ActiveStorage::Blob.service
    ActiveStorage::Blob.find_each do |blob|
      path = service.respond_to?(:path_for) ? service.path_for(blob.key) : nil
      yield blob, path
    end
  end

  def self.blob_entry(blob) = File.join(blob.key[0, 2], blob.key[2, 2], blob.key)

  def self.readme
    <<~TEXT
      Library backup, #{Time.current.utc.iso8601}

      production.sqlite3  the whole database: books, members (including sign-in details), loans, reading history.
      storage/            the cover images, in the folder layout the app uses.

      To restore: stop the library container, copy production.sqlite3 and the contents of storage/ into the app's data
      folder (the one mounted at /rails/storage), keeping the existing secret_key_base file there, then start it again.
      This file holds everyone's sign-in details, so keep it private.
    TEXT
  end

  private_class_method :snapshot_into, :copy_into, :each_cover_file, :blob_entry, :readme
end
