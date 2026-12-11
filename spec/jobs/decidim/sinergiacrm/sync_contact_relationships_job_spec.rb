# frozen_string_literal: true

require "spec_helper"

module Decidim::Sinergiacrm
  describe SyncContactRelationshipsJob do
    include_context "with stubbed SinergiaCRM API"

    let(:organization) { create(:organization) }
    let(:other_organization) { create(:organization) }
    let(:run_at) { Time.zone.local(2026, 11, 25, 10, 0, 0) }
    let(:member_id) { "a1b2c3d4-0001-4000-8000-000000000001" }
    let(:volunteer_id) { "a1b2c3d4-0002-4000-8000-000000000002" }
    let(:second_member_id) { "a1b2c3d4-0003-4000-8000-000000000003" }
    let(:person_one_id) { "c0ffee00-0001-4000-8000-000000000001" }
    let(:person_two_id) { "c0ffee00-0002-4000-8000-000000000002" }
    let(:alpha_id) { "beefcafe-0001-4000-8000-000000000001" }
    let(:relationships) { ContactRelationship.where(organization:) }
    let(:contacts) { Contact.where(organization:) }
    let(:first_page) { JSON.parse(sinergiacrm_api_fixture("stic_contacts_relationships_page_1")) }
    let(:first_attributes) { first_page["data"].first["attributes"] }

    # Stubs page 1 with the fixture after the changes made to `first_page`
    def stub_first_page(body)
      stub_request(:get, "#{sinergiacrm_api_url}/V8/module/stic_Contacts_Relationships")
        .with(query: { page: { number: "1", size: Decidim::Sinergiacrm.api[:page_size].to_s } })
        .to_return(status: 200, body: body.to_json, headers: sinergiacrm_api_headers)
    end

    before { travel_to(run_at) }

    describe "the first page" do
      subject(:perform) { described_class.perform_now(organization) }

      it "creates the relationships of the page" do
        perform

        member = relationships.find_by(sinergiacrm_id: member_id)
        volunteer = relationships.find_by(sinergiacrm_id: volunteer_id)
        expect(member).to have_attributes(
          relationship_type: "member", active: true, start_date: Date.new(2026, 1, 15), end_date: nil, synced_at: run_at
        )
        expect(member.contact).to have_attributes(sinergiacrm_id: person_one_id, name: "Fake Person One", synced_at: run_at)
        expect(member.project).to have_attributes(sinergiacrm_id: alpha_id, name: "Fake Project Alpha", synced_at: run_at)
        expect(volunteer).to have_attributes(
          relationship_type: "volunteer", active: false, start_date: Date.new(2025, 3, 1), end_date: Date.new(2025, 12, 31)
        )
      end

      it "keeps a relationship without project" do
        perform

        expect(relationships.find_by(sinergiacrm_id: volunteer_id).project).to be_nil
      end

      it "does not create relationship types" do
        expect { perform }.not_to change(RelationshipType, :count)
      end

      it "updates an existing relationship, contact and project" do
        contact = create(:sinergiacrm_contact, organization:, sinergiacrm_id: person_one_id, name: "Old", synced_at: 1.day.ago)
        relationship = create(:sinergiacrm_contact_relationship, :inactive, organization:, contact:, project: nil, sinergiacrm_id: member_id, synced_at: 1.day.ago)
        project = create(:sinergiacrm_project, organization:, sinergiacrm_id: alpha_id, name: "Old project", synced_at: 1.day.ago)

        perform

        expect(relationship.reload).to have_attributes(project:, active: true, end_date: nil, synced_at: run_at)
        expect(contact.reload).to have_attributes(name: "Fake Person One", synced_at: run_at)
        expect(project.reload).to have_attributes(name: "Fake Project Alpha", synced_at: run_at)
      end

      it "does not blank the name of an existing project" do
        project = create(:sinergiacrm_project, organization:, sinergiacrm_id: alpha_id, name: "Alpha")
        first_attributes["stic_contacts_relationships_project_name"] = ""
        stub_first_page(first_page)

        perform

        expect(project.reload.name).to eq("Alpha")
      end

      it "does not blank the name of an existing contact" do
        contact = create(:sinergiacrm_contact, organization:, sinergiacrm_id: person_one_id, name: "Person One")
        first_attributes["stic_contacts_relationships_contacts_name"] = ""
        stub_first_page(first_page)

        perform

        expect(contact.reload.name).to eq("Person One")
      end

      it "enqueues the next page with the same run timestamp" do
        expect { perform }.to have_enqueued_job(described_class).with(organization, page: 2, synced_at: run_at)
      end

      it "does not enqueue the relationship types job before the last page" do
        expect { perform }.not_to have_enqueued_job(SyncRelationshipTypesJob)
      end

      it "does not delete anything before the last page" do
        stale = create(:sinergiacrm_contact_relationship, organization:, synced_at: 1.day.ago)

        perform

        expect(ContactRelationship.exists?(stale.id)).to be(true)
      end

      it "skips a relationship without contact" do
        first_attributes.merge!(
          "stic_contacts_relationships_contactscontacts_ida" => "", "stic_contacts_relationships_contacts_name" => "",
          "stic_contacts_relationships_projectproject_ida" => "", "stic_contacts_relationships_project_name" => ""
        )
        stub_first_page(first_page)
        allow(Rails.logger).to receive(:warn)

        perform

        expect(relationships.pluck(:sinergiacrm_id)).to eq([volunteer_id])
        expect(Rails.logger).to have_received(:warn).with(/#{member_id}/)
      end

      it "does not store a relationship excluded in SinergiaCRM, nor its contact and project" do
        first_attributes["decidim_excluded"] = "1"
        stub_first_page(first_page)

        perform

        expect(relationships.pluck(:sinergiacrm_id)).to eq([volunteer_id])
        expect(contacts.pluck(:sinergiacrm_id)).to eq([person_two_id])
        expect(Project.where(organization:)).to be_empty
      end

      ["0", "", nil, false].each do |value|
        it "stores a relationship with decidim_excluded #{value.inspect}" do
          first_attributes["decidim_excluded"] = value
          stub_first_page(first_page)

          perform

          expect(relationships.pluck(:sinergiacrm_id)).to contain_exactly(member_id, volunteer_id)
        end
      end

      it "stores a blank type as nil" do
        first_attributes["relationship_type"] = ""
        stub_first_page(first_page)

        perform

        expect(relationships.find_by(sinergiacrm_id: member_id).relationship_type).to be_nil
      end

      it "locks the records it stamps, so an overlapping run cannot overwrite a newer stamp" do
        queries = []
        ActiveSupport::Notifications.subscribed(->(*args) { queries << args.last[:sql] }, "sql.active_record") { perform }

        %w(contact_relationships contacts projects).each do |table|
          expect(queries).to include(a_string_matching(/FROM "decidim_sinergiacrm_#{table}".*FOR UPDATE/))
        end
      end

      it "retries the page when another job saves the same contact at the same moment" do
        allow(Contact).to receive(:lock).and_raise(ActiveRecord::RecordNotUnique)

        expect { perform }.to have_enqueued_job(described_class).with(organization)
        expect(contacts).to be_empty
      end

      it "keeps the newer stamp of a relationship and its contact" do
        contact = create(:sinergiacrm_contact, organization:, sinergiacrm_id: person_one_id, synced_at: 1.minute.from_now)
        relationship = create(:sinergiacrm_contact_relationship, organization:, contact:, sinergiacrm_id: member_id, synced_at: 1.minute.from_now)

        perform

        expect(relationship.reload.synced_at).to eq(1.minute.from_now)
        expect(contact.reload).to have_attributes(name: "Fake Person One", synced_at: 1.minute.from_now)
      end

      [["1", true], ["0", false], [true, true], [false, false], [1, true], [0, false], ["", false], [nil, false]].each do |value, expected|
        it "casts active #{value.inspect} to #{expected}" do
          first_attributes["active"] = value
          stub_first_page(first_page)

          perform

          expect(relationships.find_by(sinergiacrm_id: member_id).active).to be(expected)
        end
      end
    end

    describe "the last page" do
      subject(:perform) { described_class.perform_now(organization, page: 2, synced_at: run_at) }

      let(:stale_contact) { create(:sinergiacrm_contact, organization:, synced_at: 1.day.ago) }
      let!(:stale) { create(:sinergiacrm_contact_relationship, organization:, contact: stale_contact, synced_at: 1.day.ago) }

      it "does not enqueue another page" do
        expect { perform }.not_to have_enqueued_job(described_class)
      end

      it "enqueues the relationship types job" do
        expect { perform }.to have_enqueued_job(SyncRelationshipTypesJob).with(organization).exactly(:once)
      end

      it "deletes the relationships and contacts not seen in the run" do
        perform

        expect(relationships.pluck(:sinergiacrm_id)).to eq([second_member_id])
        expect(contacts.pluck(:sinergiacrm_id)).to eq([person_two_id])
      end

      it "does not touch another organization" do
        other_contact = create(:sinergiacrm_contact, organization: other_organization, sinergiacrm_id: person_two_id, name: "Other", synced_at: 1.day.ago)
        other = create(:sinergiacrm_contact_relationship, organization: other_organization, contact: other_contact, sinergiacrm_id: second_member_id, synced_at: 1.day.ago)

        perform

        expect(other.reload).to have_attributes(contact: other_contact, synced_at: 1.day.ago)
        expect(other_contact.reload).to have_attributes(name: "Other", synced_at: 1.day.ago)
      end
    end

    context "when the first page is empty" do
      subject(:perform) { described_class.perform_now(organization) }

      let(:contact) { create(:sinergiacrm_contact, organization:, synced_at: 1.day.ago) }
      let!(:existing) { create(:sinergiacrm_contact_relationship, organization:, contact:, synced_at: 1.day.ago) }

      before { stub_first_page(JSON.parse(sinergiacrm_api_fixture("empty_page"))) }

      it "deletes the stored relationships and contacts" do
        perform

        expect(ContactRelationship.exists?(existing.id)).to be(false)
        expect(Contact.exists?(contact.id)).to be(false)
      end

      it "does not touch another organization" do
        other = create(:sinergiacrm_contact_relationship, organization: other_organization, synced_at: 1.day.ago)

        perform

        expect(ContactRelationship.exists?(other.id)).to be(true)
        expect(Contact.exists?(other.contact_id)).to be(true)
      end

      it "still enqueues the relationship types job" do
        expect { perform }.to have_enqueued_job(SyncRelationshipTypesJob).with(organization).exactly(:once)
      end
    end

    describe "the whole run" do
      let(:stale_contact) { create(:sinergiacrm_contact, organization:, synced_at: 1.day.ago) }
      let!(:stale) { create(:sinergiacrm_contact_relationship, organization:, contact: stale_contact, synced_at: 1.day.ago) }

      it "keeps everything stamped in the run and deletes the rest" do
        expect { perform_enqueued_jobs { described_class.perform_later(organization) } }
          .to have_performed_job(SyncRelationshipTypesJob).with(organization).exactly(:once)

        expect(relationships.pluck(:sinergiacrm_id)).to contain_exactly(member_id, volunteer_id, second_member_id)
        expect(contacts.pluck(:sinergiacrm_id)).to contain_exactly(person_one_id, person_two_id)
        expect(relationships.distinct.pluck(:synced_at)).to eq([run_at])
      end

      it "keeps the records stamped in the run with a sub-second clock" do
        travel_to(run_at + 0.123456789.seconds, with_usec: true)

        perform_enqueued_jobs { described_class.perform_later(organization) }

        expect(relationships.pluck(:sinergiacrm_id)).to contain_exactly(member_id, volunteer_id, second_member_id)
        expect(contacts.pluck(:sinergiacrm_id)).to contain_exactly(person_one_id, person_two_id)
        expect(ContactRelationship.exists?(stale.id)).to be(false)
        expect(relationships.distinct.pluck(:synced_at)).to eq([run_at])
      end

      it "deletes a stored relationship once it is excluded, and its contact when it has no other relationship" do
        contact = create(:sinergiacrm_contact, organization:, sinergiacrm_id: person_one_id, synced_at: 1.day.ago)
        excluded = create(:sinergiacrm_contact_relationship, organization:, contact:, sinergiacrm_id: member_id, synced_at: 1.day.ago)
        first_attributes["decidim_excluded"] = "1"
        stub_first_page(first_page)

        perform_enqueued_jobs { described_class.perform_later(organization) }

        expect(ContactRelationship.exists?(excluded.id)).to be(false)
        expect(Contact.exists?(contact.id)).to be(false)
        expect(relationships.pluck(:sinergiacrm_id)).to contain_exactly(volunteer_id, second_member_id)
      end

      it "keeps a contact that has another relationship not excluded" do
        first_page["data"].last["attributes"]["decidim_excluded"] = "1"
        stub_first_page(first_page)

        perform_enqueued_jobs { described_class.perform_later(organization) }

        expect(relationships.pluck(:sinergiacrm_id)).to contain_exactly(member_id, second_member_id)
        expect(contacts.pluck(:sinergiacrm_id)).to contain_exactly(person_one_id, person_two_id)
      end

      it "locks the stale contacts it deletes, so a contact stamped by another run in the meantime is kept" do
        queries = []
        ActiveSupport::Notifications.subscribed(->(*args) { queries << args.last[:sql] }, "sql.active_record") do
          perform_enqueued_jobs { described_class.perform_later(organization) }
        end

        expect(queries).to include(a_string_matching(/FROM "decidim_sinergiacrm_contacts".*"synced_at" <.*FOR UPDATE/))
        expect(Contact.exists?(stale_contact.id)).to be(false)
      end

      it "retries a failing page and deletes nothing" do
        stub_sinergiacrm_api_page("stic_Contacts_Relationships", 2, "error_400", status: 400)

        described_class.perform_now(organization)

        expect { perform_enqueued_jobs }.to have_enqueued_job(described_class).with(organization, page: 2, synced_at: run_at)
        expect(ContactRelationship.exists?(stale.id)).to be(true)
        expect(Contact.exists?(stale_contact.id)).to be(true)
      end
    end
  end
end
