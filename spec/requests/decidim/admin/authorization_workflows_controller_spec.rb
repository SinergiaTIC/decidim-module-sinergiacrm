# frozen_string_literal: true

require "spec_helper"

describe Decidim::Admin::AuthorizationWorkflowsController do
  let(:organization) { create(:organization, available_authorizations: %w(sinergiacrm_membership sinergiacrm_projects sinergiacrm_relationship_types)) }
  let(:user) { create(:user, :admin, :confirmed, organization:) }
  # Built before the request: afterwards the helpers would prefix the locale twice
  let!(:workflows_path) { decidim_admin.authorization_workflows_path }

  before do
    host! organization.host
    login_as user, scope: :user
  end

  it "lists the SinergiaCRM verifications with their help" do
    get workflows_path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include("SinergiaCRM Membership", "SinergiaCRM Projects", "SinergiaCRM Membership Types")
    expect(response.body).to include(
      "Participants must be active members of the organization.",
      "If no project is selected, being an active member of the organization is enough.",
      "If no membership type is selected, being an active member of the organization is enough."
    )
  end
end
