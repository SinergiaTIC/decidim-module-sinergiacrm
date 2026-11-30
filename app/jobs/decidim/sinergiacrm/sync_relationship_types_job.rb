# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    # The types are the options of the `relationship_type` field plus the keys
    # in use by the relationships.
    class SyncRelationshipTypesJob < Decidim::ApplicationJob
      queue_as :default

      # Overlapping runs may enqueue this job twice at the same time
      retry_on ActiveRecord::RecordNotUnique, wait: 5.seconds, attempts: 3

      def perform(organization)
        labels = option_labels
        used_keys = ContactRelationship.where(organization:).where.not(relationship_type: [nil, ""]).distinct.pluck(:relationship_type)
        keys = labels.to_h.keys | used_keys

        keys.each do |key|
          type = RelationshipType.find_or_initialize_by(organization:, key:)
          type.update!(name: labels.to_h[key].presence || type.name || key, synced_at: Time.current)
        end

        # Without an answer from the API no type is known to be gone
        RelationshipType.where(organization:).where.not(key: keys).delete_all if labels
      end

      private

      # Empty when the API does not list the options, nil when the request fails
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
