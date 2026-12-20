# Downloads the whole library (every member's data), so only an admin can.
class Admin::BackupsController < ApplicationController
  before_action :require_admin

  def create
    backup = LibraryBackup.build
    send_data backup.data, filename: LibraryBackup.filename, type: "application/zip", disposition: "attachment"
  rescue LibraryBackup::Error => e
    redirect_to admin_imports_path, alert: e.message, status: :see_other
  end
end
