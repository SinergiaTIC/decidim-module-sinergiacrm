# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Admin
      # Lists the projects synchronized from SinergiaCRM.
      class ProjectsController < Decidim::Sinergiacrm::Admin::ApplicationController
        include Decidim::Admin::Filterable

        helper_method :projects

        def index
          enforce_permission_to :read, :sinergiacrm
        end

        private

        def projects
          @projects ||= filtered_collection
        end

        def base_query
          Project.where(organization: current_organization).order(:name)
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
