# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    # Synchronizes the relationships of one contact, with the same rules as the full synchronization.
    class SyncContactJob < SyncContactRelationshipsJob
      def perform(contact, page: 1, synced_at: nil)
        return unless Decidim::Sinergiacrm.api[:enabled]

        @contact = contact
        super(contact.organization, page:, synced_at:)
      end

      private

      def api_module
        "Contacts/#{@contact.sinergiacrm_id}/relationships/stic_contacts_relationships_contacts"
      end

      def clean_up(organization, synced_at)
        ContactRelationship.where(organization:, contact: @contact, synced_at: ...synced_at).delete_all
        ApplicationRecord.transaction { Contact.lock.where(organization:, id: @contact.id, synced_at: ...synced_at).destroy_all }
      end

      def after_run(_organization); end
    end
  end
end
