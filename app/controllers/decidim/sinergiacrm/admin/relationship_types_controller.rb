# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Admin
      # Lists the relationship (membership) types synchronized from SinergiaCRM.
      class RelationshipTypesController < Decidim::Sinergiacrm::Admin::ApplicationController
        include Decidim::Admin::Filterable

        helper_method :relationship_types

        def index
          enforce_permission_to :read, :sinergiacrm
        end

        private

        def relationship_types
          @relationship_types ||= filtered_collection
        end

        def base_query
          RelationshipType.where(organization: current_organization).order(:key)
        end

        def filtered_collection
          paginate(query.result.order(:id))
        end

        def filters
          []
        end
      end
    end
  end
end
