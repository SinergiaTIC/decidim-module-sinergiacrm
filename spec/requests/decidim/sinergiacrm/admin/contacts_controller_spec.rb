# frozen_string_literal: true

require "spec_helper"

describe Decidim::Sinergiacrm::Admin::ContactsController do
  let(:organization) { create(:organization) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }

  before do
    host! organization.host
    login_as user, scope: :user
  end

  it "shows a contact of the organization" do
    contact = create(:sinergiacrm_contact, organization:, name: "Jane Roe")

    get decidim_admin_sinergiacrm.contact_path(contact)

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Jane Roe")
  end

  it "shows the SinergiaCRM ID of a contact without name and tells when it has no relationships" do
    contact = create(:sinergiacrm_contact, organization:, sinergiacrm_id: "contact-9", name: nil)

    get decidim_admin_sinergiacrm.contact_path(contact)

    expect(response.body).to include("Contact: contact-9")
    expect(response.body).to include("This contact has no relationships")
  end

  it "lists the relationships of a contact from the newest, the ones without start date last" do
    contact = create(:sinergiacrm_contact, organization:)
    { "undated" => nil, "older" => Date.new(2023, 1, 1), "newer" => Date.new(2024, 1, 1) }.each do |relationship_type, start_date|
      create(:sinergiacrm_contact_relationship, organization:, contact:, relationship_type:, start_date:)
    end

    get decidim_admin_sinergiacrm.contact_path(contact)

    expect(response.body).to match(/newer.*older.*undated/m)
  end

  it "does not show a contact of another organization" do
    contact = create(:sinergiacrm_contact, name: "Alien Contact")

    get decidim_admin_sinergiacrm.contact_path(contact)

    expect(response).to have_http_status(:not_found)
  end

  it "loads the relationships of all the listed contacts in one query" do
    create_list(:sinergiacrm_contact_relationship, 3, organization:)
    queries = []

    ActiveSupport::Notifications.subscribed(->(*args) { queries << args.last[:sql] }, "sql.active_record") do
      get decidim_admin_sinergiacrm.contacts_path
    end

    expect(queries.grep(/FROM "decidim_sinergiacrm_contact_relationships"/).size).to eq(1)
  end

  describe "the list" do
    it "sorts the contacts by name, 25 per page" do
      (1..26).to_a.shuffle.each { |number| create(:sinergiacrm_contact, organization:, name: format("Contact %02d", number)) }

      get decidim_admin_sinergiacrm.contacts_path

      expect(response.body.scan(/Contact \d\d/).uniq).to eq((1..25).map { |number| format("Contact %02d", number) })

      get decidim_admin_sinergiacrm.contacts_path, params: { page: 2 }

      expect(response.body.scan(/Contact \d\d/).uniq).to eq(["Contact 26"])
    end

    it "sorts the contacts by the column asked" do
      create(:sinergiacrm_contact, organization:, name: "Contact 01", sinergiacrm_id: "b", synced_at: 2.days.ago)
      create(:sinergiacrm_contact, organization:, name: "Contact 02", sinergiacrm_id: "c", synced_at: 1.day.ago)
      create(:sinergiacrm_contact, organization:, name: "Contact 03", sinergiacrm_id: "a", synced_at: 3.days.ago)

      { "name desc" => %w(03 02 01), "sinergiacrm_id asc" => %w(03 01 02), "synced_at desc" => %w(02 01 03) }.each do |sort, order|
        get decidim_admin_sinergiacrm.contacts_path, params: { q: { s: sort } }

        expect(response.body.scan(/Contact \d\d/).uniq).to eq(order.map { |number| "Contact #{number}" })
      end
    end

    context "when filtering" do
      let(:active_member) { create(:sinergiacrm_contact, organization:, name: "Contact 01") }
      let(:inactive_member) { create(:sinergiacrm_contact, organization:, name: "Contact 02") }
      let(:active_donor) { create(:sinergiacrm_contact, organization:, name: "Contact 03") }
      let!(:without_relationships) { create(:sinergiacrm_contact, organization:, name: "Contact 04") }

      before do
        create(:sinergiacrm_contact_relationship, organization:, contact: active_member, relationship_type: "member")
        create(:sinergiacrm_contact_relationship, :inactive, organization:, contact: inactive_member, relationship_type: "member")
        create(:sinergiacrm_contact_relationship, organization:, contact: active_donor, relationship_type: "donor")
      end

      it "filters by status" do
        get decidim_admin_sinergiacrm.contacts_path, params: { q: { with_any_status: "active" } }

        expect(response.body.scan(/Contact \d\d/).uniq).to eq(["Contact 01", "Contact 03"])

        get decidim_admin_sinergiacrm.contacts_path, params: { q: { with_any_status: "inactive" } }

        expect(response.body.scan(/Contact \d\d/).uniq).to eq(["Contact 02", "Contact 04"])
      end

      it "combines the status and the membership type" do
        get decidim_admin_sinergiacrm.contacts_path, params: { q: { with_any_status: "active", with_relationship_type: "member" } }

        expect(response.body.scan(/Contact \d\d/).uniq).to eq(["Contact 01"])
      end
    end
  end
end
