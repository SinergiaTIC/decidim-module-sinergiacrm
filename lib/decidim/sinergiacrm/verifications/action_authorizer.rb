# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Verifications
      # Checks the synchronized relationships of the verified contact on every action.
      class ActionAuthorizer < Decidim::Verifications::DefaultActionAuthorizer
        def authorize
          status_code, data = super
          return [status_code, data] unless status_code == :ok
          return [:ok, {}] if relationships.exists?

          [:unauthorized, { extra_explanation: { key: "decidim.sinergiacrm.verifications.unauthorized", params: {} } }]
        end

        protected

        # The options are lists of ids checked against the relationships, never values compared with the
        # metadata: a forged option named like a metadata key must not reach the core comparison.
        def unmatched_fields
          {}
        end

        def missing_fields
          []
        end

        private

        def relationships
          scope = ContactRelationship.active.joins(:contact).where(
            decidim_organization_id: organization_id,
            contact: { decidim_organization_id: organization_id, sinergiacrm_id: authorization.metadata["contact_id"] }
          )
          scope = scope.where(relationship_type: relationship_types) if relationship_types.any?
          scope = scope.where(project: Project.where(decidim_organization_id: organization_id, sinergiacrm_id: projects)) if projects.any?
          scope
        end

        def organization_id
          authorization.user.decidim_organization_id
        end

        def relationship_types
          option_values("relationship_types")
        end

        def projects
          option_values("projects")
        end

        def option_values(name)
          options[name].to_s.split(",").map(&:strip).compact_blank
        end
      end
    end
  end
end
