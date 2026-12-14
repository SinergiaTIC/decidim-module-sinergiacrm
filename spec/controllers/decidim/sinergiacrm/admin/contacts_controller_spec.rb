# frozen_string_literal: true

require "spec_helper"

module Decidim::Sinergiacrm
  module Admin
    describe ContactsController do
      routes { Decidim::Sinergiacrm::AdminEngine.routes }

      render_views

      let(:organization) { create(:organization) }
      let(:user) { create(:user, :admin, :confirmed, organization:) }
      let(:contact) { create(:sinergiacrm_contact, organization:) }

      before do
        request.env["decidim.current_organization"] = organization
        sign_in user, scope: :user
      end

      it_behaves_like "a SinergiaCRM admin page", -> { get :index }
      it_behaves_like "a SinergiaCRM admin page", -> { get :show, params: { id: contact.id } }

      describe "GET show" do
        it "shows a contact of the organization" do
          contact = create(:sinergiacrm_contact, organization:, name: "Jane Roe")

          get :show, params: { id: contact.id }

          expect(response).to have_http_status(:ok)
          expect(response.body).to include("Jane Roe")
        end

        it "offers to synchronize the contact, not all the data" do
          contact = create(:sinergiacrm_contact, organization:)

          get :show, params: { id: contact.id }

          expect(response.body).to include("/contacts/#{contact.id}/synchronization")
          expect(response.body).not_to include("Synchronize all with SinergiaCRM")
        end

        it "shows the SinergiaCRM ID of a contact without name and tells when it has no relationships" do
          contact = create(:sinergiacrm_contact, organization:, sinergiacrm_id: "contact-9", name: nil)

          get :show, params: { id: contact.id }

          expect(response.body).to include("Contact: contact-9")
          expect(response.body).to include("This contact has no relationships")
        end

        it "lists the relationships of a contact from the newest, the ones without start date last" do
          { "undated" => nil, "older" => Date.new(2023, 1, 1), "newer" => Date.new(2024, 1, 1) }.each do |relationship_type, start_date|
            create(:sinergiacrm_contact_relationship, organization:, contact:, relationship_type:, start_date:)
          end

          get :show, params: { id: contact.id }

          expect(response.body).to match(/newer.*older.*undated/m)
        end

        it "does not show a contact of another organization" do
          contact = create(:sinergiacrm_contact, name: "Alien Contact")

          expect { get :show, params: { id: contact.id } }.to raise_error(ActiveRecord::RecordNotFound)
        end
      end

      describe "GET index" do
        it "loads the relationships of all the listed contacts in one query" do
          create_list(:sinergiacrm_contact_relationship, 3, organization:)
          queries = []

          ActiveSupport::Notifications.subscribed(->(*args) { queries << args.last[:sql] }, "sql.active_record") { get :index }

          expect(queries.grep(/FROM "decidim_sinergiacrm_contact_relationships"/).size).to eq(1)
        end

        it "sorts the contacts by name, 25 per page" do
          (1..26).to_a.shuffle.each { |number| create(:sinergiacrm_contact, organization:, name: format("Contact %02d", number)) }

          get :index

          expect(response.body.scan(/Contact \d\d/).uniq).to eq((1..25).map { |number| format("Contact %02d", number) })

          get :index, params: { page: 2 }

          expect(response.body.scan(/Contact \d\d/).uniq).to eq(["Contact 26"])
        end

        it "sorts the contacts by the column asked" do
          create(:sinergiacrm_contact, organization:, name: "Contact 01", sinergiacrm_id: "b", synced_at: 2.days.ago)
          create(:sinergiacrm_contact, organization:, name: "Contact 02", sinergiacrm_id: "c", synced_at: 1.day.ago)
          create(:sinergiacrm_contact, organization:, name: "Contact 03", sinergiacrm_id: "a", synced_at: 3.days.ago)

          { "name desc" => %w(03 02 01), "sinergiacrm_id asc" => %w(03 01 02), "synced_at desc" => %w(02 01 03) }.each do |sort, order|
            get :index, params: { q: { s: sort } }

            expect(response.body.scan(/Contact \d\d/).uniq).to eq(order.map { |number| "Contact #{number}" })
          end
        end

        it "sorts by ID after the column asked, so the contacts with the same value keep their order between pages" do
          create(:sinergiacrm_contact, organization:)
          queries = []

          ActiveSupport::Notifications.subscribed(->(*args) { queries << args.last[:sql] }, "sql.active_record") { get :index, params: { q: { s: "synced_at desc" } } }

          expect(queries).to include(a_string_matching(/ORDER BY "decidim_sinergiacrm_contacts"."synced_at" DESC, "decidim_sinergiacrm_contacts"."id" ASC LIMIT/))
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
            get :index, params: { q: { with_any_status: "active" } }

            expect(response.body.scan(/Contact \d\d/).uniq).to eq(["Contact 01", "Contact 03"])

            get :index, params: { q: { with_any_status: "inactive" } }

            expect(response.body.scan(/Contact \d\d/).uniq).to eq(["Contact 02", "Contact 04"])
          end

          it "filters by membership type, counting only the active relationships" do
            get :index, params: { q: { with_any_relationship_type: "member" } }

            expect(response.body.scan(/Contact \d\d/).uniq).to eq(["Contact 01"])
          end

          it "combines the status and the membership type" do
            get :index, params: { q: { with_any_status: "active", with_any_relationship_type: "member" } }

            expect(response.body.scan(/Contact \d\d/).uniq).to eq(["Contact 01"])
          end
        end
      end
    end
  end
end
