# frozen_string_literal: true

require "spec_helper"

describe "rake decidim_sinergiacrm:sync", type: :task do
  let!(:organizations) { create_list(:organization, 2) }

  it "enqueues the synchronization of every organization" do
    expect { task.execute }
      .to have_enqueued_job(Decidim::Sinergiacrm::SyncAllJob).with(organizations.first)
      .and have_enqueued_job(Decidim::Sinergiacrm::SyncAllJob).with(organizations.last)
  end

  context "when the API is disabled" do
    let(:api_settings) { Decidim::Sinergiacrm.api.merge(enabled: false) }

    before { allow(Decidim::Sinergiacrm).to receive(:api).and_return(api_settings) }

    it "enqueues nothing and says why" do
      expect { task.execute }.not_to have_enqueued_job
      expect($stdout.string).to include("not configured")
    end
  end
end
