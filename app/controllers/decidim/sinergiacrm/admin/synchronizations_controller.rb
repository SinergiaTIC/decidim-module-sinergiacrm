# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Admin
      # Enqueues the synchronization of all the SinergiaCRM data of the organization, or of one contact.
      class SynchronizationsController < Decidim::Sinergiacrm::Admin::ApplicationController
        def create
          enforce_permission_to :sync, :sinergiacrm

          if params[:contact_id]
            contact = Contact.where(organization: current_organization).find(params[:contact_id])
            Decidim::Sinergiacrm::SyncContactJob.perform_later(contact)
            flash[:notice] = I18n.t("synchronizations.create.contact_success", scope: "decidim.sinergiacrm.admin")
          else
            Decidim::Sinergiacrm::SyncAllJob.perform_later(current_organization)
            flash[:notice] = I18n.t("synchronizations.create.success", scope: "decidim.sinergiacrm.admin")
          end

          redirect_back_or_to contacts_path
        end
      end
    end
  end
end
