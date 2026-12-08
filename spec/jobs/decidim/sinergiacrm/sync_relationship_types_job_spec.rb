# frozen_string_literal: true

require "spec_helper"

module Decidim::Sinergiacrm
  describe SyncRelationshipTypesJob do
    subject(:perform) { described_class.perform_now(organization) }

    include_context "with stubbed SinergiaCRM API"

    let(:organization) { create(:organization) }
    let(:other_organization) { create(:organization) }
    let(:types) { RelationshipType.where(organization:) }
    let!(:other_type) { create(:sinergiacrm_relationship_type, organization: other_organization, key: "member", name: "Other") }
    let!(:unused_other_type) { create(:sinergiacrm_relationship_type, organization: other_organization, key: "unused") }

    shared_examples "does not touch another organization" do
      it "does not touch another organization" do
        perform

        expect(other_type.reload.name).to eq("Other")
        expect(RelationshipType.exists?(unused_other_type.id)).to be(true)
      end
    end

    it "retries when another job saves the same type at the same moment" do
      allow(RelationshipType).to receive(:find_or_initialize_by).and_raise(ActiveRecord::RecordNotUnique)

      expect { perform }.to have_enqueued_job(described_class).with(organization)
    end

    context "when the field lists its options" do
      it "creates the listed types with their labels, skipping the blank key" do
        perform

        expect(types.pluck(:key, :name)).to contain_exactly(
          %w(donor Donor), ["board_directors", "Board of directors"], %w(member Member), %w(employee Employee),
          %w(beneficiary Beneficiary), %w(pre-volunteer Pre-volunteer), %w(volunteer Volunteer)
        )
      end

      it "updates the name of an existing type" do
        type = create(:sinergiacrm_relationship_type, organization:, key: "member", name: "member")

        perform

        expect(type.reload.name).to eq("Member")
      end

      it "keeps an unlisted type in use and deletes the unused ones" do
        in_use = create(:sinergiacrm_relationship_type, organization:, key: "former", name: "Former")
        unused = create(:sinergiacrm_relationship_type, organization:, key: "unused")
        create(:sinergiacrm_contact_relationship, organization:, relationship_type: "former")

        perform

        expect(in_use.reload.name).to eq("Former")
        expect(RelationshipType.exists?(unused.id)).to be(false)
      end

      it "refreshes the stamp of the kept types" do
        type = create(:sinergiacrm_relationship_type, organization:, key: "former", synced_at: 1.day.ago)
        create(:sinergiacrm_contact_relationship, organization:, relationship_type: "former")

        perform

        expect(type.reload.synced_at).to be_within(1.second).of(Time.current)
      end

      it_behaves_like "does not touch another organization"
    end

    context "when the field does not list its options" do
      let!(:named) { create(:sinergiacrm_relationship_type, organization:, key: "member", name: "Member") }
      let!(:unused) { create(:sinergiacrm_relationship_type, organization:, key: "donor") }

      before do
        stub_request(:get, "#{sinergiacrm_api_url}/V8/meta/fields/stic_Contacts_Relationships")
          .to_return(status: 200, body: sinergiacrm_api_fixture("stic_contacts_relationships_fields_without_options"), headers: sinergiacrm_api_headers)
        create(:sinergiacrm_contact_relationship, organization:, relationship_type: "member")
        create(:sinergiacrm_contact_relationship, organization:, relationship_type: "volunteer")
        create(:sinergiacrm_contact_relationship, organization:, relationship_type: nil)
      end

      it "keeps the names of the types in use" do
        perform

        expect(named.reload.name).to eq("Member")
      end

      it "creates the missing types in use with the key as name" do
        perform

        expect(types.pluck(:key, :name)).to contain_exactly(%w(member Member), %w(volunteer volunteer))
      end

      it "refreshes the stamp of the types in use" do
        named.update!(synced_at: 1.day.ago)

        perform

        expect(named.reload.synced_at).to be_within(1.second).of(Time.current)
      end

      it "deletes the unused types" do
        perform

        expect(RelationshipType.exists?(unused.id)).to be(false)
      end

      it_behaves_like "does not touch another organization"
    end

    context "when the field definitions cannot be read" do
      let!(:unused) { create(:sinergiacrm_relationship_type, organization:, key: "donor", name: "Donor") }

      before do
        stub_request(:get, "#{sinergiacrm_api_url}/V8/meta/fields/stic_Contacts_Relationships")
          .to_return(status: 400, body: sinergiacrm_api_fixture("error_400"), headers: sinergiacrm_api_headers)
        create(:sinergiacrm_contact_relationship, organization:, relationship_type: "volunteer")
        allow(Rails.logger).to receive(:warn)
      end

      it "creates the missing types in use and deletes nothing" do
        perform

        expect(types.pluck(:key, :name)).to contain_exactly(%w(donor Donor), %w(volunteer volunteer))
        expect(Rails.logger).to have_received(:warn).with(/relationship types could not be read/)
      end

      it_behaves_like "does not touch another organization"
    end
  end
end
