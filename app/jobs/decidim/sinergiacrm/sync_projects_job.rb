# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    class SyncProjectsJob < PagedSyncJob
      private

      def api_module
        "Project"
      end

      def sync_record(organization, record, synced_at)
        project = Project.lock.find_or_initialize_by(organization:, sinergiacrm_id: record["id"])
        project.update!(name: record.dig("attributes", "name").presence || project.name, synced_at: newer_synced_at(project, synced_at))
      end

      # A project missing in the list is kept while a relationship still uses it
      def clean_up(organization, synced_at)
        references = ContactRelationship.where(ContactRelationship.arel_table[:project_id].eq(Project.arel_table[:id]))

        Project.where(organization:, synced_at: ...synced_at).where.not(references.arel.exists).destroy_all
      end
    end
  end
end
