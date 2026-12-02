# frozen_string_literal: true

require "spec_helper"

describe "Admin" do
  let(:organization) { create(:organization) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }
  let(:api_enabled) { true }
  let!(:project) { create(:sinergiacrm_project, organization:, sinergiacrm_id: "project-1", name: "Youth club") }
  let!(:active_contact) { create(:sinergiacrm_contact, organization:, sinergiacrm_id: "contact-1", name: "Jane Roe") }
  let!(:inactive_contact) { create(:sinergiacrm_contact, organization:, sinergiacrm_id: "contact-2", name: "John Doe") }
  let!(:other_contact) { create(:sinergiacrm_contact, sinergiacrm_id: "contact-3", name: "Alien Contact") }
  let!(:member_relationship) { create(:sinergiacrm_contact_relationship, organization:, contact: active_contact, project:, relationship_type: "member", start_date: Date.new(2024, 1, 15)) }
  let!(:donor_relationship) { create(:sinergiacrm_contact_relationship, :inactive, organization:, contact: active_contact, project: nil, relationship_type: "donor", start_date: nil, end_date: nil) }

  before do
    allow(Decidim::Sinergiacrm).to receive(:api).and_return(Decidim::Sinergiacrm.api.merge(enabled: api_enabled))

    create(:sinergiacrm_relationship_type, organization:, key: "member", name: "Member")
    create(:sinergiacrm_relationship_type, organization:, key: "volunteer", name: "Volunteer")
    create(:sinergiacrm_contact_relationship, :inactive, organization:, contact: inactive_contact, project: nil, relationship_type: "volunteer",
                                                         start_date: Date.new(2023, 3, 1), end_date: Date.new(2023, 12, 31))

    switch_to_host(organization.host)
    login_as user, scope: :user
    visit decidim_admin_sinergiacrm.root_path
  end

  it "moves between the sections with the secondary menu" do
    click_on "Projects"

    expect(page).to have_content("SinergiaCRM / Projects", normalize_ws: true)

    click_on "Membership Types"

    expect(page).to have_content("SinergiaCRM / Membership Types", normalize_ws: true)

    click_on "Contacts"

    expect(page).to have_content("SinergiaCRM / Contacts", normalize_ws: true)
  end

  it "reaches the contacts from the main menu of a core admin page" do
    visit decidim_admin.root_path

    click_on "SinergiaCRM"

    expect(page).to have_content("SinergiaCRM / Contacts", normalize_ws: true)
    expect(page).to have_link("Jane Roe")
  end

  it "keeps the contacts section active when the address has no trailing slash" do
    visit decidim_admin_sinergiacrm.root_path.chomp("/")

    expect(page).to have_content("SinergiaCRM / Contacts", normalize_ws: true)
  end

  it "lists the contacts of the organization" do
    expect(page).to have_content("SinergiaCRM / Contacts", normalize_ws: true)
    expect(page).to have_link("Synchronize all with SinergiaCRM")

    within("tr", text: "Jane Roe") do
      expect(page).to have_content("contact-1")
      expect(page).to have_link("Jane Roe")
      expect(page).to have_content("Active")
      expect(page).to have_content(I18n.l(active_contact.synced_at, format: :decidim_short))
    end

    within("tr", text: "John Doe") do
      expect(page).to have_content("contact-2")
      expect(page).to have_content("Inactive")
    end

    expect(page).to have_no_content("Alien Contact")
  end

  it "sorts the contacts from the table headers" do
    click_on "Name"

    expect(page).to have_content(/John Doe.*Jane Roe/m)

    click_on "Name"

    expect(page).to have_content(/Jane Roe.*John Doe/m)
  end

  describe "searching and filtering contacts" do
    include_context "with filterable context"

    let(:resource_controller) { Decidim::Sinergiacrm::Admin::ContactsController }

    it "tells when no contact matches the search" do
      search_by_text("Nobody")

      expect(page).to have_content("There are no contacts matching the search criteria.")
      expect(page).to have_no_content("Synchronize with SinergiaCRM to import them")
    end

    it "searches by name and SinergiaCRM ID" do
      search_by_text("jane")

      expect(page).to have_content("Jane Roe")
      expect(page).to have_no_content("John Doe")

      search_by_text("contact-2")

      expect(page).to have_content("John Doe")
      expect(page).to have_no_content("Jane Roe")
    end

    it_behaves_like "a filtered collection", options: "Status", filter: "Active" do
      let(:in_filter) { "Jane Roe" }
      let(:not_in_filter) { "John Doe" }
    end

    it_behaves_like "a filtered collection", options: "Status", filter: "Inactive" do
      let(:in_filter) { "John Doe" }
      let(:not_in_filter) { "Jane Roe" }
    end

    it_behaves_like "a filtered collection", options: "Membership type", filter: "Member" do
      let(:in_filter) { "Jane Roe" }
      let(:not_in_filter) { "John Doe" }
    end
  end

  it "shows the relationships of a contact" do
    click_on "Jane Roe"

    expect(page).to have_content("Contact: Jane Roe")
    expect(page).to have_content("SinergiaCRM / Contacts / Jane Roe", normalize_ws: true)

    within("tr", text: "Youth club") do
      expect(page).to have_content("Member")
      expect(page).to have_content("Youth club")
      expect(page).to have_content("Active")
      expect(page).to have_content("15/01/2024")
    end

    within("tr", text: "donor") do
      expect(page).to have_content("donor Inactive #{I18n.l(donor_relationship.synced_at, format: :decidim_short)}", normalize_ws: true)
    end
  end

  it "opens the relationships of a contact from the actions" do
    within("tr", text: "John Doe") do
      click_on "Actions for John Doe", enable_aria_label: true
      click_on "View relationships"
    end

    expect(page).to have_content("Contact: John Doe")
    expect(page).to have_content("Volunteer")
    expect(page).to have_content("31/12/2023")
  end

  it "synchronizes one contact from the actions" do
    within("tr", text: "John Doe") do
      click_on "Actions for John Doe", enable_aria_label: true
      click_on "Synchronize"
    end

    expect(page).to have_content("The synchronization of the contact with SinergiaCRM has started")
    expect(page).to have_content("SinergiaCRM / Contacts", normalize_ws: true)
    expect(Decidim::Sinergiacrm::SyncContactJob).to have_been_enqueued.with(inactive_contact)
  end

  it "lists the membership types of the organization" do
    create(:sinergiacrm_relationship_type, key: "alien_key", name: "Alien type")
    click_on "Membership Types"

    expect(page).to have_content("SinergiaCRM / Membership Types", normalize_ws: true)
    within("tr", text: "Volunteer") { expect(page).to have_content("volunteer") }
    within("tr", text: "Member") { expect(page).to have_content("member") }
    expect(page).to have_no_content("alien_key")
    expect(page).to have_no_content("Alien type")
    expect(page).to have_link("Synchronize all with SinergiaCRM")
  end

  it "lists the projects of the organization" do
    create(:sinergiacrm_project, sinergiacrm_id: "alien-project", name: "Alien project")
    click_on "Projects"

    expect(page).to have_content("SinergiaCRM / Projects", normalize_ws: true)
    expect(page).to have_content("project-1")
    expect(page).to have_content("Youth club")
    expect(page).to have_no_content("alien-project")
    expect(page).to have_no_content("Alien project")
    expect(page).to have_link("Synchronize all with SinergiaCRM")
  end

  it "synchronizes all the data" do
    click_on "Projects"
    click_on "Synchronize all with SinergiaCRM"

    expect(page).to have_content("The synchronization with SinergiaCRM has started")
    expect(page).to have_content("SinergiaCRM / Projects", normalize_ws: true)
    expect(Decidim::Sinergiacrm::SyncAllJob).to have_been_enqueued.with(organization)
  end

  context "when there is no data" do
    before do
      Decidim::Sinergiacrm::Contact.destroy_all
      Decidim::Sinergiacrm::Project.destroy_all
      Decidim::Sinergiacrm::RelationshipType.destroy_all
      visit decidim_admin_sinergiacrm.root_path
    end

    it "shows the empty states" do
      expect(page).to have_content("There are no contacts")

      click_on "Membership Types"

      expect(page).to have_content("There are no membership types")

      click_on "Projects"

      expect(page).to have_content("There are no projects")
    end
  end

  context "when the API is disabled" do
    let(:api_enabled) { false }

    it "warns that the API is not configured and hides the button" do
      expect(page).to have_content("The SinergiaCRM API is not configured")
      expect(page).to have_no_link("Synchronize all with SinergiaCRM")
    end

    it "hides the synchronization of a contact in the actions" do
      within("tr", text: "John Doe") do
        click_on "Actions for John Doe", enable_aria_label: true

        expect(page).to have_link("View relationships")
        expect(page).to have_no_link("Synchronize")
      end
    end
  end

  shared_examples "hides SinergiaCRM in the main menu" do |visible_link|
    it "does not show the section in the main menu" do
      visit decidim_admin.root_path

      expect(page).to have_link(visible_link)
      expect(page).to have_no_link("SinergiaCRM")
    end
  end

  context "when the user is a participatory process admin" do
    let(:user) { create(:process_admin, :confirmed, participatory_process: create(:participatory_process, organization:)) }

    it_behaves_like "hides SinergiaCRM in the main menu", "Processes"
  end

  context "when the user is a user manager" do
    let(:user) { create(:user, :user_manager, :confirmed, organization:) }

    it_behaves_like "hides SinergiaCRM in the main menu", "Participants"
  end
end
