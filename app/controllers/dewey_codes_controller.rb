class DeweyCodesController < ApplicationController
  def index
    @classes = DeweyCode.top_level
    counts = Book.joins(:dewey_code).group(Arel.sql("SUBSTR(dewey_codes.code, 1, 1)")).count
    @counts = counts.transform_keys { |k| "#{k}00" }
  end

  def show
    @dewey_code = DeweyCode.find(params[:id])
    @children = @dewey_code.children
    prefix = @dewey_code.level == 1 ? @dewey_code.code[0] : (@dewey_code.level == 2 ? @dewey_code.code[0, 2] : @dewey_code.code)
    @books = Book.joins(:dewey_code).where("dewey_codes.code LIKE ?", "#{DeweyCode.sanitize_sql_like(prefix)}%")
                 .includes(:authors, :dewey_code, cover_image_attachment: :blob).order("dewey_codes.code").paginate(page: params[:page], per_page: 24)
  end

  # JSON for the cascading Dewey picker on the book form.
  def children
    parent = DeweyCode.find_by(id: params[:parent_id])
    codes = parent ? parent.children : DeweyCode.top_level
    render json: codes.map { |c| { id: c.id, label: c.label, level: c.level } }
  end
end
