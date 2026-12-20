# Your collections: how many books are in each, rename one, or delete one (the books stay).
class TagsController < ApplicationController
  before_action :set_tag, only: %i[update destroy]

  def index
    @tags = current_member.tags.alphabetical.left_joins(:taggings).select("tags.*, COUNT(taggings.id) AS books_count").group("tags.id")
  end

  def update
    if @tag.update(params.expect(tag: [ :name ]))
      redirect_to tags_path, notice: "Renamed."
    else
      redirect_to tags_path, alert: @tag.errors.full_messages.to_sentence
    end
  end

  def destroy
    @tag.destroy
    redirect_to tags_path, notice: "Deleted #{@tag.name}. The books are still in your library."
  end

  private

  def set_tag = @tag = current_member.tags.find(params[:id])
end
