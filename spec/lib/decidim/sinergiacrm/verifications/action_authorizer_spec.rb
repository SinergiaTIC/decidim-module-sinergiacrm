# frozen_string_literal: true

require "spec_helper"

module Decidim
  module Sinergiacrm
    module Verifications
      describe ActionAuthorizer do
        subject { described_class.new(authorization, options, component, nil).authorize }

        let(:organization) { create(:organization) }
        let(:user) { create(:user, :confirmed, organization:) }
        let(:component) { create(:dummy_component, organization:) }
        let(:contact) { create(:sinergiacrm_contact, organization:) }
        let(:project) { create(:sinergiacrm_project, organization:) }
        let(:other_project) { create(:sinergiacrm_project, organization:) }
        let(:authorization) { create(:authorization, user:, name: "sinergiacrm_membership", metadata: { "contact_id" => contact.sinergiacrm_id }) }
        let(:options) { {} }
        let(:unauthorized) { [:unauthorized, { extra_explanation: { key: "decidim.sinergiacrm.verifications.unauthorized", params: {} } }] }

        def create_relationship(*traits, **attributes)
          create(:sinergiacrm_contact_relationship, *traits, organization:, contact:, project:, relationship_type: "member", **attributes)
        end

        context "without authorization" do
          let(:authorization) { nil }

          it { is_expected.to eq([:missing, { action: :authorize }]) }
        end

        context "when the authorization has expired" do
          before do
            create_relationship
            allow(authorization).to receive(:expires_at).and_return(1.day.ago)
          end

          it { is_expected.to eq([:expired, { action: :authorize }]) }
        end

        context "when the authorization is pending" do
          let(:authorization) { create(:authorization, :pending, user:, name: "sinergiacrm_membership", metadata: { "contact_id" => contact.sinergiacrm_id }) }

          before { create_relationship }

          it { is_expected.to eq([:pending, { action: :resume }]) }
        end

        context "without options" do
          context "with an active relationship" do
            before { create_relationship }

            it { is_expected.to eq([:ok, {}]) }
          end

          context "with an active relationship without project" do
            before { create_relationship(project: nil) }

            it { is_expected.to eq([:ok, {}]) }
          end

          context "with only an inactive relationship" do
            before { create_relationship(:inactive) }

            it { is_expected.to eq(unauthorized) }
          end

          context "without relationships" do
            it { is_expected.to eq(unauthorized) }
          end

          context "when the active relationship belongs to a contact with the same id in another organization" do
            before do
              other_contact = create(:sinergiacrm_contact, sinergiacrm_id: contact.sinergiacrm_id)
              create(:sinergiacrm_contact_relationship, organization: other_contact.organization, contact: other_contact)
            end

            it { is_expected.to eq(unauthorized) }
          end
        end

        context "with blank options" do
          let(:options) { { "projects" => "", "relationship_types" => " , " } }

          before { create_relationship }

          it { is_expected.to eq([:ok, {}]) }
        end

        context "with projects" do
          let(:options) { { "projects" => "#{other_project.sinergiacrm_id}, #{project.sinergiacrm_id}" } }

          context "with an active relationship in any of the projects" do
            before { create_relationship }

            it { is_expected.to eq([:ok, {}]) }
          end

          context "with an active relationship in another project" do
            before { create_relationship(project: create(:sinergiacrm_project, organization:)) }

            it { is_expected.to eq(unauthorized) }
          end

          context "with an active relationship without project" do
            before { create_relationship(project: nil) }

            it { is_expected.to eq(unauthorized) }
          end

          context "with only an inactive relationship in the project" do
            before { create_relationship(:inactive) }

            it { is_expected.to eq(unauthorized) }
          end

          context "with unknown projects" do
            let(:options) { { "projects" => SecureRandom.uuid } }

            before { create_relationship }

            it { is_expected.to eq(unauthorized) }
          end
        end

        context "with relationship types" do
          let(:options) { { "relationship_types" => "volunteer,member" } }

          context "with an active relationship of any of the types" do
            before { create_relationship }

            it { is_expected.to eq([:ok, {}]) }
          end

          context "with an active relationship of the type without project" do
            before { create_relationship(project: nil) }

            it { is_expected.to eq([:ok, {}]) }
          end

          context "with an active relationship of another type" do
            before { create_relationship(relationship_type: "donor") }

            it { is_expected.to eq(unauthorized) }
          end

          context "with only an inactive relationship of the type" do
            before { create_relationship(:inactive) }

            it { is_expected.to eq(unauthorized) }
          end

          context "with unknown types" do
            let(:options) { { "relationship_types" => "unknown" } }

            before { create_relationship }

            it { is_expected.to eq(unauthorized) }
          end
        end

        context "with a forged option named like the metadata" do
          let(:options) { { "contact_id" => "<img src=x onerror=alert(1)>" } }

          context "with an active relationship" do
            before { create_relationship }

            it { is_expected.to eq([:ok, {}]) }
          end

          context "without relationships" do
            it { is_expected.to eq(unauthorized) }
          end
        end

        it "has the unauthorized message in the locales" do
          expect(I18n.exists?(unauthorized.last.dig(:extra_explanation, :key), :en)).to be(true)
        end
      end
    end
  end
end
