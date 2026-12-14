# frozen_string_literal: true

require "spec_helper"

module Decidim::Sinergiacrm
  module Admin
    describe RelationshipTypesController do
      routes { Decidim::Sinergiacrm::AdminEngine.routes }

      render_views

      let(:organization) { create(:organization) }
      let(:user) { create(:user, :admin, :confirmed, organization:) }

      before do
        request.env["decidim.current_organization"] = organization
        sign_in user, scope: :user
      end

      it_behaves_like "a SinergiaCRM admin page", -> { get :index }

      describe "GET index" do
        it "sorts the membership types by key, 25 per page" do
          (1..26).to_a.shuffle.each { |number| create(:sinergiacrm_relationship_type, organization:, key: format("key_%02d", number), name: format("Type %02d", number)) }

          get :index

          expect(response.body.scan(/Type \d\d/)).to eq((1..25).map { |number| format("Type %02d", number) })

          get :index, params: { page: 2 }

          expect(response.body.scan(/Type \d\d/)).to eq(["Type 26"])
        end

        it "sorts the membership types by the column asked" do
          create(:sinergiacrm_relationship_type, organization:, name: "Type 01", key: "b", synced_at: 2.days.ago)
          create(:sinergiacrm_relationship_type, organization:, name: "Type 02", key: "c", synced_at: 1.day.ago)
          create(:sinergiacrm_relationship_type, organization:, name: "Type 03", key: "a", synced_at: 3.days.ago)

          { "name desc" => %w(03 02 01), "key asc" => %w(03 01 02), "synced_at desc" => %w(02 01 03) }.each do |sort, order|
            get :index, params: { q: { s: sort } }

            expect(response.body.scan(/Type \d\d/)).to eq(order.map { |number| "Type #{number}" })
          end
        end

        it "sorts by ID after the column asked, so the membership types with the same value keep their order between pages" do
          create(:sinergiacrm_relationship_type, organization:)
          queries = []

          ActiveSupport::Notifications.subscribed(->(*args) { queries << args.last[:sql] }, "sql.active_record") { get :index, params: { q: { s: "synced_at desc" } } }

          expect(queries).to include(a_string_matching(/ORDER BY "decidim_sinergiacrm_relationship_types"."synced_at" DESC, "decidim_sinergiacrm_relationship_types"."id" ASC LIMIT/))
        end
      end
    end
  end
end
