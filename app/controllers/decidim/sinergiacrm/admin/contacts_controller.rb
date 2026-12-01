# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Admin
      # Lists the contacts synchronized from SinergiaCRM and shows their relationships.
      class ContactsController < Decidim::Sinergiacrm::Admin::ApplicationController
        include Decidim::Admin::Filterable

        helper_method :contacts, :contact, :contact_relationships, :contact_name, :relationship_type_name

        def index
          enforce_permission_to :read, :sinergiacrm
        end

        def show
          enforce_permission_to :read, :sinergiacrm

          controller_breadcrumb_items << {
            label: contact_name(contact),
            url: contact_path(contact),
            active: true
          }
        end

        private

        def contacts
          @contacts ||= filtered_collection
        end

        def contact
          @contact ||= organization_contacts.find(params[:id])
        end

        def contact_relationships
          @contact_relationships ||= contact.contact_relationships.preload(:project).order(ContactRelationship.arel_table[:start_date].desc.nulls_last, :id)
        end

        def contact_name(contact)
          contact.name.presence || contact.sinergiacrm_id
        end

        def relationship_type_name(key)
          relationship_type_names[key].presence || key
        end

        def relationship_type_names
          @relationship_type_names ||= RelationshipType.where(organization: current_organization).order(:name).pluck(:key, :name).to_h
        end

        def organization_contacts
          Contact.where(organization: current_organization)
        end

        def base_query
          organization_contacts.preload(:contact_relationships).order(:name, :id)
        end

        def search_field_predicate
          :name_or_sinergiacrm_id_cont
        end

        def filters
          [:with_any_status, :with_relationship_type]
        end

        def filters_with_values
          {
            with_any_status: %w(active inactive),
            with_relationship_type: relationship_type_names.keys
          }
        end

        def dynamically_translated_filters
          [:with_relationship_type]
        end

        def translated_with_relationship_type(key)
          relationship_type_name(key)
        end
      end
    end
  end
end
