# frozen_string_literal: true

require "spec_helper"

module Decidim::Sinergiacrm
  describe SyncProjectsJob do
    include_context "with stubbed SinergiaCRM API"

    let(:organization) { create(:organization) }
    let(:other_organization) { create(:organization) }
    let(:run_at) { Time.zone.local(2026, 11, 25, 10, 0, 0) }
    let(:alpha_id) { "beefcafe-0001-4000-8000-000000000001" }
    let(:beta_id) { "beefcafe-0002-4000-8000-000000000002" }
    let(:projects) { Project.where(organization:) }

    before { travel_to(run_at) }

    describe "a single page" do
      it "creates the projects of the page" do
        described_class.perform_now(organization)

        expect(projects.pluck(:sinergiacrm_id, :name, :synced_at)).to contain_exactly(
          [alpha_id, "Fake Project Alpha", run_at],
          [beta_id, "Fake Project Beta", run_at]
        )
      end

      it "updates an existing project" do
        project = create(:sinergiacrm_project, organization:, sinergiacrm_id: alpha_id, name: "Old name", synced_at: 1.day.ago)

        described_class.perform_now(organization)

        expect(project.reload).to have_attributes(name: "Fake Project Alpha", synced_at: run_at)
      end

      it "does not blank the name of an existing project" do
        project = create(:sinergiacrm_project, organization:, sinergiacrm_id: alpha_id, name: "Alpha")
        page = JSON.parse(sinergiacrm_api_fixture("project_page_1"))
        page["data"].first["attributes"]["name"] = ""
        stub_request(:get, "#{sinergiacrm_api_url}/V8/module/Project")
          .with(query: { page: { number: "1", size: Decidim::Sinergiacrm.api[:page_size].to_s } })
          .to_return(status: 200, body: page.to_json, headers: sinergiacrm_api_headers)

        described_class.perform_now(organization)

        expect(project.reload.name).to eq("Alpha")
      end

      it "locks the projects it stamps, so an overlapping run cannot overwrite a newer stamp" do
        queries = []
        ActiveSupport::Notifications.subscribed(->(*args) { queries << args.last[:sql] }, "sql.active_record") do
          described_class.perform_now(organization)
        end

        expect(queries.grep(/FROM "decidim_sinergiacrm_projects".*"sinergiacrm_id" =.*FOR UPDATE/).size).to eq(2)
      end

      it "locks the stale projects it deletes" do
        queries = []
        ActiveSupport::Notifications.subscribed(->(*args) { queries << args.last[:sql] }, "sql.active_record") do
          described_class.perform_now(organization)
        end

        expect(queries).to include(a_string_matching(/FROM "decidim_sinergiacrm_projects".*"synced_at" <.*FOR UPDATE/))
      end

      it "does not enqueue another page" do
        expect { described_class.perform_now(organization) }.not_to have_enqueued_job(described_class)
      end

      it "deletes the vanished projects" do
        vanished = create(:sinergiacrm_project, organization:, synced_at: 1.day.ago)

        described_class.perform_now(organization)

        expect(Project.exists?(vanished.id)).to be(false)
      end

      it "keeps a project that is not listed while a relationship references it" do
        unlisted = create(:sinergiacrm_project, organization:, synced_at: 1.day.ago)
        relationship = create(:sinergiacrm_contact_relationship, organization:, project: unlisted)

        described_class.perform_now(organization)

        expect(relationship.reload.project).to eq(unlisted)
      end

      it "keeps a project that a relationship starts using after the stale projects are read" do
        unlisted = create(:sinergiacrm_project, organization:, synced_at: 1.day.ago)
        relationship = build(:sinergiacrm_contact_relationship, organization:, project: unlisted)
        stale_read = /FROM "decidim_sinergiacrm_projects".*"synced_at" <.*FOR UPDATE/

        ActiveSupport::Notifications.subscribed(->(*args) { relationship.save! if args.last[:sql].match?(stale_read) }, "sql.active_record") do
          described_class.perform_now(organization)
        end

        expect(relationship.reload.project).to eq(unlisted)
      end

      it "does not keep a project for a relationship of another organization" do
        vanished = create(:sinergiacrm_project, organization:, synced_at: 1.day.ago)
        create(:sinergiacrm_contact_relationship, organization: other_organization, project: create(:sinergiacrm_project, organization: other_organization))

        described_class.perform_now(organization)

        expect(Project.exists?(vanished.id)).to be(false)
      end

      it "does not touch the projects of another organization" do
        same_id = create(:sinergiacrm_project, organization: other_organization, sinergiacrm_id: alpha_id, name: "Other", synced_at: 1.day.ago)
        vanished = create(:sinergiacrm_project, organization: other_organization, synced_at: 1.day.ago)

        described_class.perform_now(organization)

        expect(same_id.reload).to have_attributes(name: "Other", synced_at: 1.day.ago)
        expect(Project.exists?(vanished.id)).to be(true)
      end
    end

    context "with an empty result" do
      before do
        stub_request(:get, "#{sinergiacrm_api_url}/V8/module/Project")
          .with(query: hash_including({}))
          .to_return(status: 200, body: sinergiacrm_api_fixture("empty_page"), headers: sinergiacrm_api_headers)
      end

      it "deletes the stored projects" do
        project = create(:sinergiacrm_project, organization:, synced_at: 1.day.ago)

        expect { described_class.perform_now(organization) }.not_to have_enqueued_job(described_class)
        expect(Project.exists?(project.id)).to be(false)
      end

      it "keeps a project while a relationship references it" do
        project = create(:sinergiacrm_project, organization:, synced_at: 1.day.ago)
        create(:sinergiacrm_contact_relationship, organization:, project:)

        described_class.perform_now(organization)

        expect(Project.exists?(project.id)).to be(true)
      end
    end

    context "when a project has a newer stamp" do
      let!(:project) { create(:sinergiacrm_project, organization:, sinergiacrm_id: alpha_id, synced_at: 1.minute.from_now) }

      it "keeps it and the project survives the cleanup of the older run" do
        described_class.perform_now(organization)

        expect(project.reload).to have_attributes(name: "Fake Project Alpha", synced_at: 1.minute.from_now)
      end
    end

    context "when the relationships job runs in parallel" do
      let(:later_run_at) { run_at + 1.second }
      let(:first_page) { JSON.parse(sinergiacrm_api_fixture("project_page_1")).deep_merge("meta" => { "total-pages" => 2 }) }

      before do
        stub_request(:get, "#{sinergiacrm_api_url}/V8/module/Project")
          .with(query: { page: { number: "1", size: Decidim::Sinergiacrm.api[:page_size].to_s } })
          .to_return(status: 200, body: first_page.to_json, headers: sinergiacrm_api_headers)
        stub_sinergiacrm_api_page("Project", 2, "stic_contacts_relationships_page_2")
      end

      it "keeps a project the older relationships run references" do
        travel_to(later_run_at)
        described_class.perform_now(organization)
        SyncContactRelationshipsJob.perform_now(organization, page: 1, synced_at: run_at)
        described_class.perform_now(organization, page: 2, synced_at: later_run_at)

        project = projects.find_by(sinergiacrm_id: alpha_id)
        expect(project.synced_at).to eq(later_run_at)
        expect(ContactRelationship.find_by(sinergiacrm_id: "a1b2c3d4-0001-4000-8000-000000000001").project).to eq(project)
      end
    end

    context "with two pages" do
      # Any paged fixture works here, only the ids and names are read
      before do
        stub_sinergiacrm_api_page("Project", 1, "stic_contacts_relationships_page_1")
        stub_sinergiacrm_api_page("Project", 2, "stic_contacts_relationships_page_2")
      end

      let!(:vanished) { create(:sinergiacrm_project, organization:, synced_at: 1.day.ago) }

      it "enqueues the next page with the same run timestamp" do
        expect { described_class.perform_now(organization) }
          .to have_enqueued_job(described_class).with(organization, page: 2, synced_at: run_at)
      end

      it "does not delete anything before the last page" do
        described_class.perform_now(organization)

        expect(Project.exists?(vanished.id)).to be(true)
      end

      it "deletes the vanished projects after the last page" do
        perform_enqueued_jobs { described_class.perform_later(organization) }

        expect(projects.pluck(:sinergiacrm_id)).to contain_exactly(
          "a1b2c3d4-0001-4000-8000-000000000001",
          "a1b2c3d4-0002-4000-8000-000000000002",
          "a1b2c3d4-0003-4000-8000-000000000003"
        )
      end

      it "still cleans up when a later page is empty" do
        stub_request(:get, "#{sinergiacrm_api_url}/V8/module/Project")
          .with(query: { page: { number: "2", size: Decidim::Sinergiacrm.api[:page_size].to_s } })
          .to_return(status: 200, body: sinergiacrm_api_fixture("empty_page"), headers: sinergiacrm_api_headers)

        perform_enqueued_jobs { described_class.perform_later(organization) }

        expect(Project.exists?(vanished.id)).to be(false)
        expect(projects.count).to eq(2)
      end

      context "when a page fails" do
        before do
          stub_sinergiacrm_api_page("Project", 2, "error_400", status: 400)
          allow(Rails.logger).to receive(:error)
          described_class.perform_now(organization)
        end

        it "retries the page and deletes nothing" do
          expect { perform_enqueued_jobs }.to have_enqueued_job(described_class).with(organization, page: 2, synced_at: run_at)
          expect(Project.exists?(vanished.id)).to be(true)
        end

        it "drops the run after the sixth failure" do
          6.times { perform_enqueued_jobs }

          expect(enqueued_jobs).to be_empty
          expect(Rails.logger).to have_received(:error).with(/SyncProjectsJob gave up/)
          expect(Project.exists?(vanished.id)).to be(true)
        end
      end
    end
  end
end
