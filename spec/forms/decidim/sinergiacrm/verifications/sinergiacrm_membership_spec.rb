# frozen_string_literal: true

require "spec_helper"
require "decidim/dev/test/authorization_shared_examples"

module Decidim
  module Sinergiacrm
    module Verifications
      describe SinergiacrmMembership do
        subject(:handler) { described_class.from_params(user:) }

        let(:organization) { create(:organization) }
        let(:user) { create(:user, :confirmed, organization:) }
        let(:contact) { create(:sinergiacrm_contact, organization:) }
        let(:provider) { "sinergia_crm" }
        let(:uid) { "Contacts:#{contact.sinergiacrm_id}" }
        let(:contact_not_found) { I18n.t("decidim.sinergiacrm.verifications.errors.contact_not_found") }

        before { create(:identity, user:, provider:, uid:) }

        it_behaves_like "an authorization handler"

        it { is_expected.to be_valid }

        it "stores only the contact id in the metadata" do
          expect(subject.metadata).to eq(contact_id: contact.sinergiacrm_id)
        end

        it "has a label for the metadata shown when renewing the verification" do
          %w(sinergiacrm_membership sinergiacrm_projects sinergiacrm_relationship_types).each do |name|
            expect(I18n.exists?("decidim.authorization_handlers.#{name}.fields.contact_id")).to be(true)
          end
        end

        it "builds the unique id from the workflow and the contact id" do
          expect(subject.unique_id).to eq(Digest::SHA256.hexdigest("sinergiacrm_membership-#{contact.sinergiacrm_id}-#{Rails.application.secret_key_base}"))
        end

        it "uses the workflow name" do
          expect(subject.handler_name).to eq("sinergiacrm_membership")
        end

        shared_examples "a participant without contact" do
          it "is not valid" do
            expect(subject).not_to be_valid
            expect(subject.errors[:base]).to eq [contact_not_found]
          end

          it "does not register a conflict with the authorizations that have no unique id" do
            create(:authorization, user: create(:user, organization:), name: "csv_census", unique_id: nil)

            expect { Decidim::Verifications::AuthorizeUser.call(subject, organization) }.not_to change(Decidim::Verifications::Conflict, :count)
          end
        end

        context "without a SinergiaCRM identity" do
          let(:provider) { "facebook" }

          it_behaves_like "a participant without contact"
        end

        context "with an account identity" do
          let(:uid) { "Accounts:#{contact.sinergiacrm_id}" }

          it_behaves_like "a participant without contact"
        end

        context "with an account identity and a contact identity" do
          let(:uid) { "Accounts:#{SecureRandom.uuid}" }

          before { create(:identity, user:, provider:, uid: "Contacts:#{contact.sinergiacrm_id}") }

          it { is_expected.to be_valid }
        end

        context "when the contact is not synchronized" do
          let(:uid) { "Contacts:#{SecureRandom.uuid}" }

          it_behaves_like "a participant without contact"
        end

        context "when the contact only exists in another organization" do
          let(:contact) { create(:sinergiacrm_contact) }

          it_behaves_like "a participant without contact"
        end

        context "without user" do
          subject { described_class.from_params({}) }

          it_behaves_like "a participant without contact"
        end

        context "when another participant is already verified with the same contact" do
          let(:other_user) { create(:user, :confirmed, organization:) }

          before { create(:authorization, user: other_user, name: "sinergiacrm_membership", unique_id: subject.unique_id) }

          it "is not valid" do
            expect(subject).not_to be_valid
            expect(subject.errors[:base]).to eq [I18n.t("decidim.authorization_handlers.errors.duplicate_authorization")]
          end
        end

        describe SinergiacrmProjects do
          it { is_expected.to be_valid }

          it "uses its own workflow name" do
            expect(subject.handler_name).to eq("sinergiacrm_projects")
          end
        end

        describe SinergiacrmRelationshipTypes do
          it { is_expected.to be_valid }

          it "uses its own workflow name" do
            expect(subject.handler_name).to eq("sinergiacrm_relationship_types")
          end
        end
      end
    end
  end
end
