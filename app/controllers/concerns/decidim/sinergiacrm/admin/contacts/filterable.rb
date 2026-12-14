# frozen_string_literal: true

require "active_support/concern"

module Decidim
  module Sinergiacrm
    module Admin
      module Contacts
        module Filterable
          extend ActiveSupport::Concern

          included do
            include Decidim::Admin::Filterable

            private

            def base_query
              organization_contacts.preload(:contact_relationships).order(:name)
            end

            def filtered_collection
              paginate(query.result.order(:id))
            end

            def search_field_predicate
              :name_or_sinergiacrm_id_cont
            end

            def filters
              [:with_any_status, :with_any_relationship_type]
            end

            def filters_with_values
              {
                with_any_status: %w(active inactive),
                with_any_relationship_type: relationship_type_names.keys
              }
            end

            def dynamically_translated_filters
              [:with_any_relationship_type]
            end

            def translated_with_any_relationship_type(key)
              relationship_type_name(key)
            end
          end
        end
      end
    end
  end
end
