# frozen_string_literal: true

require "spec_helper"

module Decidim::Sinergiacrm
  module Admin
    describe SynchronizationsController do
      routes { Decidim::Sinergiacrm::AdminEngine.routes }

      let(:organization) { create(:organization) }
      let(:user) { create(:user, :admin, :confirmed, organization:) }
      let(:contact) { create(:sinergiacrm_contact, organization:) }
      let(:referer) { "http://test.host/en/admin/sinergiacrm/projects" }

      before do
        request.env["decidim.current_organization"] = organization
        sign_in user, scope: :user
      end

      it_behaves_like "a SinergiaCRM admin page", -> { post :create }
      it_behaves_like "a SinergiaCRM admin page", -> { post :create, params: { contact_id: contact.id } }

      describe "POST create" do
        before { request.env["HTTP_REFERER"] = referer }

        it "enqueues the synchronization of the organization only and goes back" do
          create(:organization)

          expect { post :create }.to have_enqueued_job(SyncAllJob).exactly(:once)
          expect(SyncAllJob).to have_been_enqueued.with(organization)

          expect(response).to redirect_to(referer)
          expect(flash[:notice]).to eq("The synchronization with SinergiaCRM has started. The data will be updated in a few minutes.")
        end

        context "without a referer" do
          let(:referer) { nil }

          it "goes to the contacts list" do
            post :create

            expect(response).to redirect_to(contacts_path)
          end
        end

        context "when the API is disabled" do
          before { allow(Decidim::Sinergiacrm).to receive(:api).and_return(Decidim::Sinergiacrm.api.merge(enabled: false)) }

          it "does not enqueue the synchronization and goes back with an alert" do
            expect { post :create }.not_to have_enqueued_job(SyncAllJob)

            expect(response).to redirect_to(referer)
            expect(flash[:alert]).to eq(I18n.t("decidim.core.actions.unauthorized"))
          end

          context "without a referer" do
            let(:referer) { nil }

            it "goes to the admin dashboard" do
              post :create

              expect(response).to redirect_to("/en/admin/")
            end
          end
        end

        context "with a contact" do
          it "enqueues the synchronization of the contact and goes back" do
            expect { post :create, params: { contact_id: contact.id } }.to have_enqueued_job(SyncContactJob).with(contact).exactly(:once)
            expect(SyncAllJob).not_to have_been_enqueued

            expect(response).to redirect_to(referer)
            expect(flash[:notice]).to eq("The synchronization of the contact with SinergiaCRM has started. Its data will be updated in a few minutes.")
          end

          it "does not find a contact of another organization and enqueues nothing" do
            contact = create(:sinergiacrm_contact)

            expect { post :create, params: { contact_id: contact.id } }.to raise_error(ActiveRecord::RecordNotFound)
            expect(SyncContactJob).not_to have_been_enqueued
            expect(SyncAllJob).not_to have_been_enqueued
          end

          context "when the API is disabled" do
            before { allow(Decidim::Sinergiacrm).to receive(:api).and_return(Decidim::Sinergiacrm.api.merge(enabled: false)) }

            it "does not enqueue the synchronization and goes back with an alert" do
              expect { post :create, params: { contact_id: contact.id } }.not_to have_enqueued_job(SyncContactJob)

              expect(response).to redirect_to(referer)
              expect(flash[:alert]).to eq(I18n.t("decidim.core.actions.unauthorized"))
            end
          end
        end
      end
    end
  end
end
