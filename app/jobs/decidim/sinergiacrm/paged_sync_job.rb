# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    # Synchronizes a SinergiaCRM module page by page and removes the records
    # that are gone after the last page.
    class PagedSyncJob < Decidim::ApplicationJob
      queue_as :default

      # Parallel jobs may create the same project or contact at the same time
      retry_on ActiveRecord::RecordNotUnique, wait: 5.seconds, attempts: 3

      retry_on Api::Error, wait: :polynomially_longer, attempts: 3 do |job, error|
        Rails.logger.error("SinergiaCRM #{job.class.name.demodulize} gave up: #{error.message}")
      end

      def perform(organization, page: 1, synced_at: nil)
        # Whole seconds, so the timestamp is not changed by the job serialization
        synced_at ||= Time.current.change(usec: 0)
        result = Api::Client.new.records(api_module, page:)

        ApplicationRecord.transaction do
          result[:records].each { |record| sync_record(organization, record, synced_at) }
        end

        if page == 1 && result[:records].empty?
          # A misconfigured API user sees nothing
          Rails.logger.warn("SinergiaCRM #{api_module} returned no records for organization #{organization.id}, nothing deleted")
          after_run(organization)
        elsif page < result[:total_pages]
          self.class.perform_later(organization, page: page + 1, synced_at:)
        else
          clean_up(organization, synced_at)
          after_run(organization)
        end
      end

      private

      def after_run(_organization); end

      # Overlapping runs stamp the same records
      def newer_synced_at(record, synced_at)
        [record.synced_at, synced_at].compact.max
      end
    end
  end
end
