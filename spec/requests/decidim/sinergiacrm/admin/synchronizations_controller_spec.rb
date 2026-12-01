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
end
