# frozen_string_literal: true

require "spec_helper"

describe Decidim::Sinergiacrm::Admin::SynchronizationsController do
  subject { post decidim_admin_sinergiacrm.synchronization_path, headers: { "HTTP_REFERER" => referer } }

  let(:organization) { create(:organization) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }
  let(:referer) { "http://#{organization.host}#{decidim_admin_sinergiacrm.projects_path}" }

  before do
    host! organization.host
    login_as user, scope: :user
  end

  it "enqueues the synchronization of the organization only and goes back" do
    create(:organization)

    expect { subject }.to have_enqueued_job(Decidim::Sinergiacrm::SyncAllJob).exactly(:once)
    expect(Decidim::Sinergiacrm::SyncAllJob).to have_been_enqueued.with(organization)

    expect(response).to redirect_to(referer)
    expect(flash[:notice]).to eq("The synchronization with SinergiaCRM has started. The data will be updated in a few minutes.")
  end

  context "without a referer" do
    let(:referer) { nil }

    it "goes to the contacts list" do
      subject

      expect(response).to redirect_to(decidim_admin_sinergiacrm.contacts_path)
    end
  end

  context "when the API is disabled" do
    before { allow(Decidim::Sinergiacrm).to receive(:api).and_return(Decidim::Sinergiacrm.api.merge(enabled: false)) }

    it "does not enqueue the synchronization and goes back with an alert" do
      expect { subject }.not_to have_enqueued_job(Decidim::Sinergiacrm::SyncAllJob)

      expect(response).to redirect_to(referer)
      expect(flash[:alert]).to eq(I18n.t("decidim.core.actions.unauthorized"))
    end

    context "without a referer" do
      let(:referer) { nil }
      # Built before the request: afterwards the helper would prefix the locale twice
      let!(:admin_root_path) { decidim_admin.root_path }

      it "goes to the admin dashboard" do
        subject

        expect(response).to redirect_to(admin_root_path)
      end
    end
  end

  describe "one contact" do
    subject { post decidim_admin_sinergiacrm.contact_synchronization_path(contact), headers: { "HTTP_REFERER" => referer } }

    let(:contact) { create(:sinergiacrm_contact, organization:) }
    let(:referer) { "http://#{organization.host}#{decidim_admin_sinergiacrm.contacts_path}" }

    it "enqueues the synchronization of the contact and goes back" do
      expect { subject }.to have_enqueued_job(Decidim::Sinergiacrm::SyncContactJob).with(contact).exactly(:once)
      expect(Decidim::Sinergiacrm::SyncAllJob).not_to have_been_enqueued

      expect(response).to redirect_to(referer)
      expect(flash[:notice]).to eq("The synchronization of the contact with SinergiaCRM has started. Its data will be updated in a few minutes.")
    end

    context "with a contact of another organization" do
      let(:contact) { create(:sinergiacrm_contact) }

      it "is not found and enqueues nothing" do
        subject

        expect(response).to have_http_status(:not_found)
        expect(Decidim::Sinergiacrm::SyncContactJob).not_to have_been_enqueued
        expect(Decidim::Sinergiacrm::SyncAllJob).not_to have_been_enqueued
      end
    end

    context "when the API is disabled" do
      before { allow(Decidim::Sinergiacrm).to receive(:api).and_return(Decidim::Sinergiacrm.api.merge(enabled: false)) }

      it "does not enqueue the synchronization and goes back with an alert" do
        expect { subject }.not_to have_enqueued_job(Decidim::Sinergiacrm::SyncContactJob)

        expect(response).to redirect_to(referer)
        expect(flash[:alert]).to eq(I18n.t("decidim.core.actions.unauthorized"))
      end
    end
  end
end
