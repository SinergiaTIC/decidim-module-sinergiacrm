# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    # The relationship types are synchronized when the relationships job finishes.
    class SyncAllJob < Decidim::ApplicationJob
      queue_as :default

      def perform(organization)
        return unless Decidim::Sinergiacrm.api[:enabled]

        SyncProjectsJob.perform_later(organization)
        SyncContactRelationshipsJob.perform_later(organization)
      end
    end
  end
end
