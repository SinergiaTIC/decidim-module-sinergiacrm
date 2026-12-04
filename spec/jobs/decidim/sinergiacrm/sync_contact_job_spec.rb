# frozen_string_literal: true

require "spec_helper"

module Decidim::Sinergiacrm
  describe SyncContactJob do
    include_context "with stubbed SinergiaCRM API"

    subject(:perform) { perform_enqueued_jobs { described_class.perform_later(contact) } }

    let(:organization) { create(:organization) }
    let(:run_at) { Time.zone.local(2026, 11, 25, 10, 0, 0) }
    let(:person_one_id) { "c0ffee00-0001-4000-8000-000000000001" }
    let(:member_id) { "a1b2c3d4-0001-4000-8000-000000000001" }
    let(:volunteer_id) { "a1b2c3d4-0004-4000-8000-000000000004" }
    let(:alpha_id) { "beefcafe-0001-4000-8000-000000000001" }
    let(:beta_id) { "beefcafe-0002-4000-8000-000000000002" }
    let(:contact) { create(:sinergiacrm_contact, organization:, sinergiacrm_id: person_one_id, name: "Old name", synced_at: 1.day.ago) }
    let(:relationships) { ContactRelationship.where(organization:) }
    let(:contact_url) { "#{sinergiacrm_api_url}/V8/module/Contacts/#{person_one_id}/relationships/stic_contacts_relationships_contacts" }
    let(:first_page) { JSON.parse(sinergiacrm_api_fixture("contact_relationships_page_1")) }
    let(:first_attributes) { first_page["data"].first["attributes"] }

    def stub_contact_page(page, body, status: 200)
      stub_request(:get, contact_url)
        .with(query: { page: { number: page.to_s, size: Decidim::Sinergiacrm.api[:page_size].to_s } })
        .to_return(status:, body: body.to_json, headers: sinergiacrm_api_headers)
    end

    before do
      travel_to(run_at)
      stub_contact_page(1, first_page)
    end

    it "updates the changed relationships of the contact, the contact and its projects" do
      relationship = create(:sinergiacrm_contact_relationship, :inactive, organization:, contact:, project: nil, sinergiacrm_id: member_id, synced_at: 1.day.ago)

      perform

      expect(relationship.reload).to have_attributes(active: true, relationship_type: "member", start_date: Date.new(2026, 1, 15), synced_at: run_at)
      expect(relationship.project).to have_attributes(sinergiacrm_id: alpha_id, name: "Fake Project Alpha")
      expect(contact.reload).to have_attributes(name: "Fake Person One", synced_at: run_at)
    end

    it "creates a new relationship of the contact" do
      perform

      expect(relationships.find_by(sinergiacrm_id: volunteer_id)).to have_attributes(
        contact:, relationship_type: "volunteer", active: false, start_date: Date.new(2025, 9, 1), end_date: Date.new(2026, 6, 30), synced_at: run_at
      )
      expect(relationships.find_by(sinergiacrm_id: volunteer_id).project).to have_attributes(sinergiacrm_id: beta_id, name: "Fake Project Beta")
    end

    it "removes a relationship of the contact no longer returned" do
      stale = create(:sinergiacrm_contact_relationship, organization:, contact:, synced_at: 1.day.ago)

      perform

      expect(ContactRelationship.exists?(stale.id)).to be(false)
      expect(contact.contact_relationships.pluck(:sinergiacrm_id)).to contain_exactly(member_id, volunteer_id)
    end

    it "skips a relationship excluded in SinergiaCRM and removes its stored copy" do
      excluded = create(:sinergiacrm_contact_relationship, organization:, contact:, sinergiacrm_id: member_id, synced_at: 1.day.ago)
      first_attributes["decidim_excluded"] = "1"
      stub_contact_page(1, first_page)

      perform

      expect(ContactRelationship.exists?(excluded.id)).to be(false)
      expect(contact.contact_relationships.pluck(:sinergiacrm_id)).to eq([volunteer_id])
      expect(Project.where(organization:, sinergiacrm_id: alpha_id)).to be_empty
    end

    it "does not touch the other contacts nor the same contact of another organization" do
      other_contact = create(:sinergiacrm_contact, organization:, synced_at: 1.day.ago)
      other = create(:sinergiacrm_contact_relationship, organization:, contact: other_contact, synced_at: 1.day.ago)
      alien_contact = create(:sinergiacrm_contact, sinergiacrm_id: person_one_id, name: "Alien", synced_at: 1.day.ago)
      alien = create(:sinergiacrm_contact_relationship, organization: alien_contact.organization, contact: alien_contact, sinergiacrm_id: member_id, synced_at: 1.day.ago)

      perform

      expect(other.reload.synced_at).to eq(1.day.ago)
      expect(other_contact.reload.synced_at).to eq(1.day.ago)
      expect(alien.reload).to have_attributes(contact: alien_contact, synced_at: 1.day.ago)
      expect(alien_contact.reload).to have_attributes(name: "Alien", synced_at: 1.day.ago)
    end

    it "reads every page with the same run timestamp" do
      stale = create(:sinergiacrm_contact_relationship, organization:, contact:, synced_at: 1.day.ago)
      second_page = first_page.merge("data" => [first_page["data"].pop])
      first_page["meta"].merge!("total-pages" => 2, "records-on-this-page" => 1)
      stub_contact_page(1, first_page)
      stub_contact_page(2, second_page)

      perform

      expect(ContactRelationship.exists?(stale.id)).to be(false)
      expect(contact.contact_relationships.pluck(:sinergiacrm_id)).to contain_exactly(member_id, volunteer_id)
      expect(contact.contact_relationships.distinct.pluck(:synced_at)).to eq([run_at])
      expect(a_request(:get, contact_url).with(query: hash_including({}))).to have_been_made.twice
    end

    context "when the first page is empty" do
      let!(:existing) { create(:sinergiacrm_contact_relationship, organization:, contact:, synced_at: 1.day.ago) }

      before { stub_contact_page(1, JSON.parse(sinergiacrm_api_fixture("empty_page"))) }

      it "deletes the relationships of the contact and the contact" do
        perform

        expect(ContactRelationship.exists?(existing.id)).to be(false)
        expect(Contact.exists?(contact.id)).to be(false)
      end

      it "does not touch the other contacts" do
        other = create(:sinergiacrm_contact_relationship, organization:, synced_at: 1.day.ago)

        perform

        expect(ContactRelationship.exists?(other.id)).to be(true)
        expect(Contact.exists?(other.contact_id)).to be(true)
      end
    end

    context "when SinergiaCRM answers with an error" do
      let!(:existing) { create(:sinergiacrm_contact_relationship, organization:, contact:, synced_at: 1.day.ago) }

      before do
        stub_request(:get, contact_url).with(query: hash_including({}))
                                       .to_return(status: 400, body: sinergiacrm_api_fixture("error_400"), headers: sinergiacrm_api_headers)
        allow(Rails.logger).to receive(:error)
      end

      it "retries, then gives up and deletes nothing" do
        perform

        expect(a_request(:get, contact_url).with(query: hash_including({}))).to have_been_made.times(3)
        expect(Rails.logger).to have_received(:error).with(/SyncContactJob gave up/)
        expect(ContactRelationship.exists?(existing.id)).to be(true)
        expect(Contact.exists?(contact.id)).to be(true)
      end
    end

    it "removes the contact when all its relationships are excluded, like the full synchronization" do
      first_page["data"].each { |record| record["attributes"]["decidim_excluded"] = "1" }
      stub_contact_page(1, first_page)
      relationship = create(:sinergiacrm_contact_relationship, organization:, contact:, sinergiacrm_id: member_id, synced_at: 1.day.ago)

      perform

      expect(ContactRelationship.exists?(relationship.id)).to be(false)
      expect(Contact.exists?(contact.id)).to be(false)
    end

    it "locks the contact it deletes, so a contact stamped by another run in the meantime is kept" do
      first_page["data"].each { |record| record["attributes"]["decidim_excluded"] = "1" }
      stub_contact_page(1, first_page)

      queries = []
      ActiveSupport::Notifications.subscribed(->(*args) { queries << args.last[:sql] }, "sql.active_record") { perform }

      expect(queries).to include(a_string_matching(/FROM "decidim_sinergiacrm_contacts".*"synced_at" <.*FOR UPDATE/))
      expect(Contact.exists?(contact.id)).to be(false)
    end

    it "does not enqueue the relationship types job" do
      expect { described_class.perform_now(contact) }.not_to have_enqueued_job(SyncRelationshipTypesJob)
    end

    context "when the API is disabled" do
      before { allow(Decidim::Sinergiacrm).to receive(:api).and_return(Decidim::Sinergiacrm.api.merge(enabled: false)) }

      it "does not call SinergiaCRM nor change anything" do
        relationship = create(:sinergiacrm_contact_relationship, organization:, contact:, synced_at: 1.day.ago)

        perform

        expect(a_request(:get, contact_url).with(query: hash_including({}))).not_to have_been_made
        expect(ContactRelationship.exists?(relationship.id)).to be(true)
      end
    end
  end
end
