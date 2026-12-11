# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    class SyncContactRelationshipsJob < PagedSyncJob
      private

      def api_module
        "stic_Contacts_Relationships"
      end

      def sync_record(organization, record, synced_at)
        attributes = record["attributes"]
        # SinergiaCRM marks the relationships that must not be copied to Decidim
        return if ActiveModel::Type::Boolean.new.cast(attributes["decidim_excluded"])

        contact = sync_contact(organization, attributes, synced_at)
        if contact.nil?
          Rails.logger.warn("SinergiaCRM contact relationship #{record["id"]} has no contact, skipped")
          return
        end

        relationship = ContactRelationship.lock.find_or_initialize_by(organization:, sinergiacrm_id: record["id"])
        relationship.update!(
          contact:,
          project: sync_project(organization, attributes, synced_at),
          relationship_type: attributes["relationship_type"].presence,
          active: ActiveModel::Type::Boolean.new.cast(attributes["active"]) || false,
          start_date: attributes["start_date"].presence,
          end_date: attributes["end_date"].presence,
          synced_at: newer_synced_at(relationship, synced_at)
        )
      end

      def sync_contact(organization, attributes, synced_at)
        sinergiacrm_id = attributes["stic_contacts_relationships_contactscontacts_ida"]
        return if sinergiacrm_id.blank?

        contact = Contact.lock.find_or_initialize_by(organization:, sinergiacrm_id:)
        contact.update!(
          name: attributes["stic_contacts_relationships_contacts_name"].presence || contact.name,
          synced_at: newer_synced_at(contact, synced_at)
        )
        contact
      end

      def sync_project(organization, attributes, synced_at)
        sinergiacrm_id = attributes["stic_contacts_relationships_projectproject_ida"]
        return if sinergiacrm_id.blank?

        project = Project.lock.find_or_initialize_by(organization:, sinergiacrm_id:)
        project.update!(
          name: attributes["stic_contacts_relationships_project_name"].presence || project.name,
          synced_at: newer_synced_at(project, synced_at)
        )
        project
      end

      def clean_up(organization, synced_at)
        ContactRelationship.where(organization:, synced_at: ...synced_at).delete_all
        # Locked, so a contact stamped by another run in the meantime is kept
        ApplicationRecord.transaction { Contact.lock.where(organization:, synced_at: ...synced_at).destroy_all }
      end

      def after_run(organization)
        SyncRelationshipTypesJob.perform_later(organization)
      end
    end
  end
end
