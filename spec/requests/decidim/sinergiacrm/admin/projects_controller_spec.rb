# frozen_string_literal: true

require "spec_helper"

describe Decidim::Sinergiacrm::Admin::ProjectsController do
  let(:organization) { create(:organization) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }

  before do
    host! organization.host
    login_as user, scope: :user
  end

  it "sorts the projects by name, 25 per page" do
    (1..26).to_a.shuffle.each { |number| create(:sinergiacrm_project, organization:, name: format("Project %02d", number)) }

    get decidim_admin_sinergiacrm.projects_path

    expect(response.body.scan(/Project \d\d/)).to eq((1..25).map { |number| format("Project %02d", number) })

    get decidim_admin_sinergiacrm.projects_path, params: { page: 2 }

    expect(response.body.scan(/Project \d\d/)).to eq(["Project 26"])
  end

  it "sorts the projects by the column asked" do
    create(:sinergiacrm_project, organization:, name: "Project 01", sinergiacrm_id: "b", synced_at: 2.days.ago)
    create(:sinergiacrm_project, organization:, name: "Project 02", sinergiacrm_id: "c", synced_at: 1.day.ago)
    create(:sinergiacrm_project, organization:, name: "Project 03", sinergiacrm_id: "a", synced_at: 3.days.ago)

    { "name desc" => %w(03 02 01), "sinergiacrm_id asc" => %w(03 01 02), "synced_at desc" => %w(02 01 03) }.each do |sort, order|
      get decidim_admin_sinergiacrm.projects_path, params: { q: { s: sort } }

      expect(response.body.scan(/Project \d\d/)).to eq(order.map { |number| "Project #{number}" })
    end
  end
end
