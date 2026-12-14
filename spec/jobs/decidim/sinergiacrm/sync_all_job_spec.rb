# frozen_string_literal: true

require "spec_helper"

module Decidim::Sinergiacrm
  describe SyncAllJob do
    subject(:perform) { described_class.perform_now(organization) }

    let!(:organization) { create(:organization) }

    it "enqueues the synchronization jobs of the organization" do
      expect { perform }
        .to have_enqueued_job(SyncProjectsJob).with(organization)
        .and have_enqueued_job(SyncContactRelationshipsJob).with(organization)
    end

    it "enqueues nothing else" do
      expect { perform }.to have_enqueued_job.exactly(2).times
    end

    context "when the API is disabled" do
      let(:api_settings) { Decidim::Sinergiacrm.api.merge(enabled: false) }

      before { allow(Decidim::Sinergiacrm).to receive(:api).and_return(api_settings) }

      it "enqueues nothing" do
        expect { perform }.not_to have_enqueued_job
      end
    end
  end
end
