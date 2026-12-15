# frozen_string_literal: true

require "spec_helper"

describe "Verifications" do
  let(:organization) { create(:organization, available_authorizations: %w(sinergiacrm_membership sinergiacrm_projects)) }
  let(:user) { create(:user, :confirmed, organization:) }
  let(:contact) { create(:sinergiacrm_contact, organization:) }
  let(:project) { create(:sinergiacrm_project, organization:) }
  let!(:relationship) { create(:sinergiacrm_contact_relationship, organization:, contact:, project:) }

  before do
    switch_to_host(organization.host)
    login_as user, scope: :user
  end

  {
    "sinergiacrm_membership" => "If your membership status has changed since then, click Send to verify it again.",
    "sinergiacrm_projects" => "If you have joined a new project since then, click Send to verify your participation again.",
    "sinergiacrm_relationship_types" => "If your membership types have changed since then, click Send to verify them again."
  }.each do |handler, message|
    it "explains how #{handler} works" do
      visit decidim_verifications.new_authorization_path(handler:)

      expect(page).to have_content(message)
    end
  end

  it "does not show the explanation to the admins who impersonate a participant" do
    login_as create(:user, :admin, :confirmed, organization:), scope: :user
    visit decidim_admin.new_impersonatable_user_impersonation_path(impersonatable_user_id: create(:user, :managed, organization:).id)

    expect(page).to have_content("SinergiaCRM Membership")
    expect(page).to have_no_content("verified automatically")
  end

  context "when the participant has a synchronized contact" do
    before { create(:identity, user:, provider: "sinergia_crm", uid: "Contacts:#{contact.sinergiacrm_id}") }

    it "gets verified" do
      visit decidim_verifications.authorizations_path
      click_on "SinergiaCRM Membership"

      expect(page).to have_content("Verify with SinergiaCRM Membership")

      click_on "Send"

      expect(page).to have_content("You have been successfully authorized.")
      expect(Decidim::Authorization.find_by(user:, name: "sinergiacrm_membership").metadata).to eq("contact_id" => contact.sinergiacrm_id)
    end
  end

  context "when the participant has no synchronized contact" do
    before { create(:identity, user:, provider: "sinergia_crm", uid: "Contacts:#{SecureRandom.uuid}") }

    it "shows that the contact was not found" do
      visit decidim_verifications.authorizations_path
      click_on "SinergiaCRM Membership"
      click_on "Send"

      expect(page).to have_content("Your SinergiaCRM contact was not found.")
      expect(Decidim::Authorization.where(user:)).to be_empty
    end
  end

  context "when an action requires a project" do
    let(:participatory_process) { create(:participatory_process, :with_steps, organization:) }
    let!(:component) do
      create(
        :proposal_component,
        :with_creation_enabled,
        participatory_space: participatory_process,
        permissions: {
          "create" => {
            "authorization_handlers" => {
              "sinergiacrm_projects" => { "options" => { "projects" => project.sinergiacrm_id } }
            }
          }
        }
      )
    end

    before { create(:authorization, user:, name: "sinergiacrm_projects", metadata: { "contact_id" => contact.sinergiacrm_id }) }

    it "is allowed only while the relationship in the project is active" do
      visit main_component_path(component)
      click_on "New proposal"

      expect(page).to have_content("Create new proposal")

      relationship.update!(active: false)
      visit main_component_path(component)
      click_on "New proposal"

      within "#authorizationModal" do
        expect(page).to have_content("Not authorized")
        expect(page).to have_content("Your SinergiaCRM membership does not allow you to perform this action.")
      end
    end
  end
end
