# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    # Copies a SinergiaCRM module page by page. After the last page it deletes
    # the records that are no longer in SinergiaCRM.
    class PagedSyncJob < Decidim::ApplicationJob
      queue_as :default

      # Two jobs can save the same record at the same moment, then the page is retried
      retry_on ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid, ActiveRecord::InvalidForeignKey

      retry_on Api::Error, wait: :polynomially_longer, attempts: 3 do |job, error|
        Rails.logger.error("SinergiaCRM #{job.class.name.demodulize} gave up: #{error.message}")
      end

      def perform(organization, page: 1, synced_at: nil)
        # In whole seconds, so the timestamp is the same in Ruby and in the database
        synced_at ||= Time.current.change(usec: 0)
        result = Api::Client.new.records(api_module, page:)

        ApplicationRecord.transaction do
          result[:records].each { |record| sync_record(organization, record, synced_at) }
        end

        if page == 1 && result[:records].empty?
          # No records usually means the API user lacks permissions, so nothing is deleted
          Rails.logger.warn("SinergiaCRM #{api_module} returned no records for organization #{organization.id}, nothing deleted")
          after_run(organization)
        elsif page < result[:total_pages]
          # The next page gets the same first argument as this one
          self.class.perform_later(arguments.first, page: page + 1, synced_at:)
        else
          clean_up(organization, synced_at)
          after_run(organization)
        end
      end

      private

      def after_run(_organization); end

      # A record already stamped by a newer run keeps that stamp
      def newer_synced_at(record, synced_at)
        [record.synced_at, synced_at].compact.max
      end
    end
  end
end
