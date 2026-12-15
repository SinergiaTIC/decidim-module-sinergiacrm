# frozen_string_literal: true

require "spec_helper"

describe "Permissions" do
  let(:organization) { create(:organization, available_authorizations:) }
  let(:available_authorizations) { %w(dummy_authorization_handler sinergiacrm_projects sinergiacrm_relationship_types) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }
  let(:participatory_process) { create(:participatory_process, organization:) }
  let!(:component) { create(:proposal_component, participatory_space: participatory_process) }
  let(:permissions_path) { Decidim::EngineRouter.admin_proxy(participatory_process).edit_component_permissions_path(component_id: component.id) }
  let(:handlers) { component.reload.permissions.dig("create", "authorization_handlers") }

  before do
    create(:sinergiacrm_project, organization:, sinergiacrm_id: "project-1", name: "Youth club")
    create(:sinergiacrm_project, organization:, sinergiacrm_id: "project-2", name: "Adult club")
    create(:sinergiacrm_project, organization:, sinergiacrm_id: "project-3", name: "Choir")
    create(:sinergiacrm_project, sinergiacrm_id: "project-4", name: "Alien project")
    create(:sinergiacrm_relationship_type, organization:, key: "member", name: "Member")
    create(:sinergiacrm_relationship_type, organization:, key: "volunteer", name: "Volunteer")
    create(:sinergiacrm_relationship_type, organization:, key: "donor", name: "Donor")
    create(:sinergiacrm_relationship_type, key: "alien", name: "Alien type")

    switch_to_host(organization.host)
    login_as user, scope: :user
  end

  def open_options(handler)
    within("#authorization-handler-#{handler}") { find(".ts-control").click }
  end

  def select_option(handler, name)
    open_options(handler)
    find("[role=option]", text: name, exact_text: true).click
    page.active_element.send_keys(:escape)
  end

  it "saves the selected projects and membership types" do
    visit permissions_path

    within ".create-permission" do
      check "SinergiaCRM Projects (Direct)"
      select_option("sinergiacrm_projects", "Youth club")
      select_option("sinergiacrm_projects", "Choir")

      check "SinergiaCRM Membership Types (Direct)"
      select_option("sinergiacrm_relationship_types", "Volunteer")
      select_option("sinergiacrm_relationship_types", "Member")
    end

    click_on "Submit"

    expect(page).to have_content("Permissions updated successfully.")
    expect(handlers).to eq(
      "sinergiacrm_projects" => { "options" => { "projects" => "project-1,project-3" } },
      "sinergiacrm_relationship_types" => { "options" => { "relationship_types" => "volunteer,member" } }
    )

    visit permissions_path

    within ".create-permission" do
      expect(page).to have_content("Youth club")
      expect(page).to have_content("Choir")
      expect(page).to have_content("Volunteer")
      expect(page).to have_content("Member")
      expect(page).to have_no_content("Adult club")
      expect(page).to have_no_content("Donor")
    end
  end

  it "tells that an empty list allows any active member" do
    visit permissions_path

    within ".create-permission" do
      check "SinergiaCRM Projects (Direct)"

      expect(page).to have_content("If none is selected, being an active member of the organization is enough.")
    end
  end

  it "does not offer the projects and membership types of other organizations" do
    visit permissions_path

    within ".create-permission" do
      check "SinergiaCRM Projects (Direct)"
      open_options("sinergiacrm_projects")
    end

    expect(page).to have_css("[role=option]", text: "Youth club")
    expect(page).to have_no_css("[role=option]", text: "Alien project")

    page.active_element.send_keys(:escape)

    within ".create-permission" do
      check "SinergiaCRM Membership Types (Direct)"
      open_options("sinergiacrm_relationship_types")
    end

    expect(page).to have_css("[role=option]", text: "Volunteer")
    expect(page).to have_no_css("[role=option]", text: "Alien type")
  end

  it "offers all the options again after picking a searched one" do
    visit permissions_path

    within ".create-permission" do
      check "SinergiaCRM Projects (Direct)"
      open_options("sinergiacrm_projects")
      page.active_element.send_keys("club")

      expect(page).to have_no_css("[role=option]", text: "Choir")

      find("[role=option]", text: "Youth club").click

      expect(page).to have_css("[role=option]", text: "Choir")
      expect(page).to have_css("[role=option]", text: "Adult club")
    end
  end

  context "with a saved selection" do
    before do
      component.update!(
        permissions: {
          "create" => {
            "authorization_handlers" => {
              "sinergiacrm_projects" => { "options" => { "projects" => "project-1,project-2,removed-project" } },
              "sinergiacrm_relationship_types" => { "options" => { "relationship_types" => "member,volunteer" } }
            }
          }
        }
      )
      visit permissions_path
    end

    it "removes one item of each option" do
      within ".create-permission" do
        expect(page).to have_content("Youth club")
        expect(page).to have_content("Adult club")
        expect(page).to have_content("removed-project")

        find("[data-value='removed-project']").click_on("Remove")
        find("[data-value='volunteer']").click_on("Remove")
      end

      click_on "Submit"

      expect(page).to have_content("Permissions updated successfully.")
      expect(handlers).to eq(
        "sinergiacrm_projects" => { "options" => { "projects" => "project-1,project-2" } },
        "sinergiacrm_relationship_types" => { "options" => { "relationship_types" => "member" } }
      )
    end

    it "keeps the selection when the handler is unchecked and checked again" do
      within ".create-permission" do
        uncheck "SinergiaCRM Projects (Direct)"
        check "SinergiaCRM Projects (Direct)"
        select_option("sinergiacrm_projects", "Choir")
      end

      click_on "Submit"

      expect(page).to have_content("Permissions updated successfully.")
      expect(handlers.dig("sinergiacrm_projects", "options", "projects")).to eq("project-1,project-2,removed-project,project-3")
    end
  end

  context "when the organization only has the membership types verification" do
    let(:available_authorizations) { %w(sinergiacrm_relationship_types) }

    it "saves the selected membership types" do
      visit permissions_path

      within ".create-permission" do
        check "SinergiaCRM Membership Types (Direct)"
        select_option("sinergiacrm_relationship_types", "Donor")
      end

      click_on "Submit"

      expect(page).to have_content("Permissions updated successfully.")
      expect(handlers).to eq("sinergiacrm_relationship_types" => { "options" => { "relationship_types" => "donor" } })
    end
  end

  context "when the organization has none of the SinergiaCRM verifications" do
    let(:available_authorizations) { %w(dummy_authorization_handler) }

    it "saves the permissions of the other verifications" do
      visit permissions_path

      within ".create-permission" do
        check "Example authorization (Direct)"
        fill_in "Allowed postal codes", with: "08002"
      end

      click_on "Submit"

      expect(page).to have_content("Permissions updated successfully.")
      expect(handlers).to eq("dummy_authorization_handler" => { "options" => { "allowed_postal_codes" => "08002" } })
    end
  end
end
