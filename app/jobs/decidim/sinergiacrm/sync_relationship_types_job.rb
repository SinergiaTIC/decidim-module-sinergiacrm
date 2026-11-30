# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    # Saves the options of the SinergiaCRM `relationship_type` field, plus any
    # type used by a relationship that is missing from them.
    class SyncRelationshipTypesJob < Decidim::ApplicationJob
      queue_as :default

      # Two of these jobs can save the same type at the same moment, then the job is retried
      retry_on ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid

      def perform(organization)
        labels = option_labels
        used_keys = ContactRelationship.where(organization:).where.not(relationship_type: [nil, ""]).distinct.pluck(:relationship_type)
        keys = labels.to_h.keys | used_keys

        keys.each do |key|
          type = RelationshipType.find_or_initialize_by(organization:, key:)
          type.update!(name: labels.to_h[key].presence || type.name || key, synced_at: Time.current)
        end

        # Types are only deleted when SinergiaCRM answered with its list
        RelationshipType.where(organization:).where.not(key: keys).delete_all if labels
      end

      private

      # Returns {} when SinergiaCRM lists no options and nil when the request fails
      def option_labels
        option_items = Api::Client.new.fields("stic_Contacts_Relationships").dig("relationship_type", "option_items")
        option_items.is_a?(Hash) ? option_items.except("") : {}
      rescue Api::Error => e
        Rails.logger.warn("SinergiaCRM relationship types could not be read, only the keys in use are kept: #{e.message}")
        nil
      end
    end
  end
end
