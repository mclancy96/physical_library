require "rails_helper"

RSpec.describe "Managing series", type: :request do
  let(:admin) { create(:member, :admin) }
  let(:member) { create(:member) }
  let!(:saga) { Series.create!(name: "Hades x Persephone Saga", created_by: admin, updated_by: admin) }
  let!(:short) { Series.create!(name: "Hades x Persephone", created_by: admin, updated_by: admin) }
  let!(:one) { create(:book, title: "Hades", author_names: "Scarlett St. Clair", series: saga, series_position: 1) }
  let!(:two) { create(:book, title: "Persephone", series: saga, series_position: 2) }
  let!(:three) { create(:book, title: "Odysseus", series: short, series_position: 3) }

  def sign_in_as(who)
    post session_path, params: { login: who.email, password: "password123" }, headers: ua
  end

  context "as an admin" do
    before { sign_in_as(admin) }

    it "renames, renumbers, and removes books from a series" do
      patch series_path(saga), params: { series: { name: "Hades Saga" }, positions: { one.id.to_s => "1.5", two.id.to_s => "" }, remove: [ two.id ] }, headers: ua
      expect(response).to redirect_to(series_path(saga))
      expect(saga.reload.name).to eq("Hades Saga")
      expect(one.reload.series_position).to eq(1.5)
      expect(two.reload.series).to be_nil
      expect(two.series_position).to be_nil
    end

    it "removes a series once its last book is taken out" do
      patch series_path(short), params: { series: { name: short.name }, remove: [ three.id ] }, headers: ua
      expect(response).to redirect_to(series_index_path)
      expect(Series.exists?(short.id)).to be(false)
      expect(three.reload.series).to be_nil
    end

    it "refuses a rename that collides with another series and points to merge" do
      patch series_path(saga), params: { series: { name: "hades x persephone" } }, headers: ua
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.body).to include("Merge into another series")
      expect(saga.reload.name).to eq("Hades x Persephone Saga")
    end

    it "merges one series into another, keeping numbers, and removes the old one" do
      post merge_series_path(saga), params: { target_id: short.id }, headers: ua
      expect(response).to redirect_to(series_path(short))
      expect(Series.exists?(saga.id)).to be(false)
      expect([ one, two, three ].map { |b| b.reload.series_id }.uniq).to eq([ short.id ])
      expect([ one, two ].map(&:series_position)).to eq([ 1, 2 ])
    end

    it "won't merge a series into itself" do
      post merge_series_path(saga), params: { target_id: saga.id }, headers: ua
      expect(Series.exists?(saga.id)).to be(true)
      expect(one.reload.series).to eq(saga)
    end

    it "deletes a series but keeps its books" do
      delete series_path(saga), headers: ua
      expect(response).to redirect_to(series_index_path)
      expect(Book.where(id: [ one.id, two.id ]).count).to eq(2)
      expect(one.reload.series).to be_nil
    end

    it "drops a series automatically when its last book moves to another" do
      three.update!(series_name: "Something Else")
      expect(Series.exists?(short.id)).to be(false)
    end

    it "shows the manage page" do
      get edit_series_path(saga), headers: ua
      expect(response.body).to include("Hades", "Persephone", "Scarlett St. Clair", "Delete series")
    end
  end

  context "as an ordinary member" do
    before { sign_in_as(member) }

    it "can browse but not change anything" do
      get series_path(saga), headers: ua
      expect(response).to have_http_status(:ok)
      expect(response.body).not_to include("Manage")
      patch series_path(saga), params: { series: { name: "Nope" } }, headers: ua
      post merge_series_path(saga), params: { target_id: short.id }, headers: ua
      delete series_path(saga), headers: ua
      get edit_series_path(saga), headers: ua
      expect(saga.reload.name).to eq("Hades x Persephone Saga")
      expect(Series.exists?(saga.id)).to be(true)
    end
  end
end
