# frozen_string_literal: true

require "spec_helper"

describe Decidim::Sinergiacrm::Admin::ApplicationController do
  let(:organization) { create(:organization) }
  let(:contact) { create(:sinergiacrm_contact, organization:) }
  # Built before the request: afterwards the helpers would prefix the locale twice
  let!(:admin_root_path) { decidim_admin.root_path }
  let!(:admin_terms_path) { decidim_admin.admin_terms_show_path }

  pages = {
    "the contacts" => -> { get decidim_admin_sinergiacrm.contacts_path },
    "a contact" => -> { get decidim_admin_sinergiacrm.contact_path(contact) },
    "the projects" => -> { get decidim_admin_sinergiacrm.projects_path },
    "the membership types" => -> { get decidim_admin_sinergiacrm.relationship_types_path },
    "the synchronization" => -> { post decidim_admin_sinergiacrm.synchronization_path },
    "the synchronization of a contact" => -> { post decidim_admin_sinergiacrm.contact_synchronization_path(contact) }
  }

  before do
    host! organization.host
    login_as user, scope: :user
  end

  shared_examples "refuses every page" do |status:, location: nil, alert: nil|
    pages.each do |name, request|
      it "refuses #{name}" do
        instance_exec(&request)

        expect(response).to have_http_status(status)
        expect(response).to redirect_to(public_send(location)) if location
        expect(flash[:alert]).to eq(alert && I18n.t(alert))
        expect(Decidim::Sinergiacrm::SyncAllJob).not_to have_been_enqueued
        expect(Decidim::Sinergiacrm::SyncContactJob).not_to have_been_enqueued
      end
    end
  end

  context "when the user is a participant" do
    let(:user) { create(:user, :confirmed, organization:) }

    it_behaves_like "refuses every page", status: :not_found
  end

  context "when the user is a participatory process admin" do
    let(:participatory_process) { create(:participatory_process, organization:) }
    let(:user) { create(:process_admin, :confirmed, participatory_process:) }

    it_behaves_like "refuses every page", status: :found, location: :admin_root_path, alert: "decidim.core.actions.unauthorized"
  end

  context "when the user is a user manager" do
    let(:user) { create(:user, :user_manager, :confirmed, organization:) }

    it_behaves_like "refuses every page", status: :found, location: :admin_root_path, alert: "decidim.core.actions.unauthorized"
  end

  context "when the admin has not accepted the admin terms of service" do
    let(:user) { create(:user, :admin, :confirmed, organization:, admin_terms_accepted_at: nil) }

    it_behaves_like "refuses every page", status: :found, location: :admin_terms_path
  end

  context "when the admin belongs to another organization" do
    let(:user) { create(:user, :admin, :confirmed) }

    it_behaves_like "refuses every page", status: :not_found
  end
end
