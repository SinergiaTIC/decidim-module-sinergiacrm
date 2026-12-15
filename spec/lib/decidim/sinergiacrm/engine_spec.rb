# frozen_string_literal: true

require "spec_helper"

describe Decidim::Sinergiacrm::Engine do
  let(:organization) { create(:organization) }

  it_behaves_like "clean engine"

  it "registers the login provider in Decidim" do
    expect(Decidim.omniauth_providers[:sinergia_crm]).to include(enabled: true, icon_path: "media/images/sinergiacrm-icon.png")
  end

  it "does not expose the client credentials in the provider settings" do
    expect(Decidim.omniauth_providers[:sinergia_crm].keys).to contain_exactly(:enabled, :icon_path)
  end

  it "enables the provider for organizations without custom settings" do
    expect(organization.enabled_omniauth_providers).to have_key(:sinergia_crm)
  end

  it "makes the provider available to the user model" do
    expect(Decidim::User.omniauth_providers).to include(:sinergia_crm)
  end

  it "adds the authorization route" do
    expect(Decidim::Core::Engine.routes.url_helpers.user_sinergia_crm_omniauth_authorize_path).to eq("/users/auth/sinergia_crm")
  end

  describe "authorization workflows" do
    let(:authorizer) { "Decidim::Sinergiacrm::Verifications::ActionAuthorizer" }

    def workflow(name)
      Decidim::Verifications.find_workflow_manifest(name)
    end

    it "registers the membership workflow" do
      expect(workflow("sinergiacrm_membership")).to have_attributes(form: "Decidim::Sinergiacrm::Verifications::SinergiacrmMembership", action_authorizer: authorizer, icon: "user-star-line")
      expect(workflow("sinergiacrm_membership").options.attributes).to be_empty
    end

    it "registers the projects workflow" do
      expect(workflow("sinergiacrm_projects")).to have_attributes(form: "Decidim::Sinergiacrm::Verifications::SinergiacrmProjects", action_authorizer: authorizer, icon: "folder-line")
      expect(workflow("sinergiacrm_projects").options.attributes.keys).to eq([:projects])
      expect(workflow("sinergiacrm_projects").options.attributes[:projects].type).to eq(:string)
    end

    it "registers the relationship types workflow" do
      expect(workflow("sinergiacrm_relationship_types")).to have_attributes(form: "Decidim::Sinergiacrm::Verifications::SinergiacrmRelationshipTypes", action_authorizer: authorizer, icon: "price-tag-3-line")
      expect(workflow("sinergiacrm_relationship_types").options.attributes.keys).to eq([:relationship_types])
      expect(workflow("sinergiacrm_relationship_types").options.attributes[:relationship_types].type).to eq(:string)
    end
  end
end
