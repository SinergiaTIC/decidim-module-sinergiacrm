# frozen_string_literal: true

require "spec_helper"

# The routes constraint answers 404 to the users who cannot enter the admin dashboard of the organization
describe Decidim::Sinergiacrm::AdminEngine do
  let(:organization) { create(:organization) }
  let(:contact) { create(:sinergiacrm_contact, organization:) }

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

  shared_examples "does not find any page" do
    pages.each do |name, request|
      it "does not find #{name}" do
        instance_exec(&request)

        expect(response).to have_http_status(:not_found)
        expect(Decidim::Sinergiacrm::SyncAllJob).not_to have_been_enqueued
        expect(Decidim::Sinergiacrm::SyncContactJob).not_to have_been_enqueued
      end
    end
  end

  context "when the user is a participant" do
    let(:user) { create(:user, :confirmed, organization:) }

    it_behaves_like "does not find any page"
  end

  context "when the admin belongs to another organization" do
    let(:user) { create(:user, :admin, :confirmed) }

    it_behaves_like "does not find any page"
  end
end
