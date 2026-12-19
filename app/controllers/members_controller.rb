class MembersController < ApplicationController
  before_action :require_admin, except: %i[index show]
  before_action :set_member, only: %i[show edit update destroy]

  def index
    @members = Member.alphabetical
      .select("members.*, (SELECT COUNT(*) FROM borrowings WHERE borrowings.member_id = members.id AND borrowings.returned_on IS NULL) AS borrowed_count,
               (SELECT COUNT(*) FROM reservations WHERE reservations.member_id = members.id AND reservations.status = 0) AS reserved_count,
               (SELECT COUNT(*) FROM read_statuses WHERE read_statuses.member_id = members.id AND read_statuses.status = 2) AS read_count,
               (SELECT COUNT(*) FROM likes WHERE likes.member_id = members.id) AS likes_count")
  end

  def show
    Lending.expire_reservations!
    @borrowings = @member.borrowings.active.includes(:book).order(:due_on)
    @reservations = @member.reservations.active.includes(:book).order(:reserved_on)
    @liked = @member.liked_books.includes(:authors, cover_image_attachment: :blob).order("likes.created_at DESC").limit(24)
    @reading = @member.read_statuses.reading.includes(:book).order(updated_at: :desc)
    @finished = @member.read_statuses.completed.includes(:book).order(finished_on: :desc).limit(24)
  end

  def new
    @member = Member.new
  end

  def create
    @member = Member.new(member_params)
    if @member.save
      redirect_to members_path, notice: "Added #{@member.name}."
    else
      render :new, status: :unprocessable_content
    end
  end

  def edit; end

  def update
    attrs = member_params
    attrs = attrs.except(:password, :password_confirmation) if attrs[:password].blank?
    if @member.update(attrs)
      redirect_to members_path, notice: "Saved #{@member.name}."
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    if @member == current_member
      redirect_to members_path, alert: "You can't delete yourself."
    elsif @member.last_admin?
      redirect_to members_path, alert: "Keep at least one admin."
    else
      @member.destroy
      redirect_to members_path, notice: "Deleted #{@member.name}.", status: :see_other
    end
  end

  private

  def set_member = @member = Member.find(params[:id])

  def member_params
    params.expect(member: %i[name email password password_confirmation admin joined_on])
  end
end
