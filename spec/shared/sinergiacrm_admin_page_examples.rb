# frozen_string_literal: true

# Refuses the users who can enter the admin panel but not the SinergiaCRM section.
shared_examples "a SinergiaCRM admin page" do |request|
  shared_examples "refuses the request" do |location, alert|
    it "redirects and enqueues nothing" do
      instance_exec(&request)

      expect(response).to redirect_to(location)
      expect(flash[:alert]).to eq(alert && I18n.t(alert))
      expect(Decidim::Sinergiacrm::SyncAllJob).not_to have_been_enqueued
      expect(Decidim::Sinergiacrm::SyncContactJob).not_to have_been_enqueued
    end
  end

  context "when the user is a participatory process admin" do
    let(:user) { create(:process_admin, :confirmed, participatory_process: create(:participatory_process, organization:)) }

    it_behaves_like "refuses the request", "/en/admin/", "decidim.core.actions.unauthorized"
  end

  context "when the user is a user manager" do
    let(:user) { create(:user, :user_manager, :confirmed, organization:) }

    it_behaves_like "refuses the request", "/en/admin/", "decidim.core.actions.unauthorized"
  end

  context "when the admin has not accepted the admin terms of service" do
    let(:user) { create(:user, :admin, :confirmed, organization:, admin_terms_accepted_at: nil) }

    it_behaves_like "refuses the request", "/en/admin/admin_terms/show", nil
  end
end
