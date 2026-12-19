# Backs the "Add …" option in the form dropdowns: makes (or finds) the record for a typed name and returns
# its id, so the form can submit ids. Exact name only; never a lookalike, so what is typed is what is made.
class LookupsController < ApplicationController
  KINDS = { "author" => Author, "series" => Series, "genre" => Genre, "publisher" => Publisher, "shelf" => Shelf }.freeze

  def create
    return head :forbidden unless admin?

    model = KINDS[params[:kind].to_s]
    return head :unprocessable_content unless model

    record = model == Author ? Author.exact(params[:name]) : model.named(params[:name])
    return head :unprocessable_content unless record

    render json: { id: record.id, name: record.name }
  rescue ActiveRecord::RecordInvalid
    head :unprocessable_content
  end
end
