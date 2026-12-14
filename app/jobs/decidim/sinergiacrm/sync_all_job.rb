# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    # Starts the synchronization of all the SinergiaCRM data of an organization.
    class SyncAllJob < ApplicationJob
      queue_as :default

      def perform(organization)
        return unless Decidim::Sinergiacrm.api[:enabled]

        SyncProjectsJob.perform_later(organization)
        SyncContactRelationshipsJob.perform_later(organization)
      end
    end
  end
end
