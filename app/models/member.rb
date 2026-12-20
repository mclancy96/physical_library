class Member < ApplicationRecord
  has_secure_password

  has_many :sessions, dependent: :destroy
  has_many :likes, dependent: :destroy
  has_many :liked_books, through: :likes, source: :book
  has_many :borrowings, dependent: :destroy
  has_many :active_borrowings, -> { active }, class_name: "Borrowing"
  has_many :borrowed_books, through: :active_borrowings, source: :book
  has_many :reservations, dependent: :destroy
  has_many :read_statuses, dependent: :destroy
  has_many :push_subscriptions, dependent: :destroy
  has_many :tags, dependent: :destroy
  validates :reading_goal, numericality: { only_integer: true, greater_than: 0, less_than_or_equal_to: 1000 }, allow_nil: true
  validates :reminder_time, format: { with: /\A([01]\d|2[0-3]):[0-5]\d\z/, message: "must be a time like 09:00" }
  normalizes :reading_goal, with: ->(v) { v.presence }
  has_many :created_books, class_name: "Book", foreign_key: :created_by_id, inverse_of: :created_by, dependent: :nullify

  normalizes :email, with: ->(e) { e.strip.downcase }
  normalizes :name, with: ->(n) { n.strip }

  validates :name, presence: true, uniqueness: { case_sensitive: false }, length: { in: 2..40 }
  validates :email, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :password, length: { in: 6..72 }, allow_nil: true
  validate :keep_an_admin, on: :update

  before_validation { self.joined_on ||= Date.current }

  scope :alphabetical, -> { order(:name) }
  scope :admins, -> { where(admin: true) }

  def self.setup_required? = none?

  # Sign in with either name or email.
  def self.authenticate_by_login(login, password)
    login = login.to_s.strip
    return nil if login.blank? || password.blank?
    member = find_by(email: login.downcase) || where("LOWER(name) = ?", login.downcase).first
    member&.authenticate(password) || nil
  end

  def reading_status_for(book) = read_statuses.where(book: book).order(updated_at: :desc).first
  def current_read_for(book) = read_statuses.where(book: book, status: %i[unread reading]).order(updated_at: :desc).first
  def liked?(book) = likes.exists?(book: book)
  def last_admin? = admin? && Member.admins.count == 1

  private

  def keep_an_admin
    errors.add(:admin, "can't be removed from the last admin") if admin_changed?(from: true, to: false) && Member.admins.where.not(id: id).none?
  end
end
