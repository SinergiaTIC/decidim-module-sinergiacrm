# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Admin
      # Enqueues the synchronization of all the SinergiaCRM data of the organization.
      class SynchronizationsController < Decidim::Sinergiacrm::Admin::ApplicationController
        def create
          enforce_permission_to :sync, :sinergiacrm

          Decidim::Sinergiacrm::SyncAllJob.perform_later(current_organization)

          redirect_back_or_to contacts_path, notice: I18n.t("synchronizations.create.success", scope: "decidim.sinergiacrm.admin")
        end
      end
    end
  end
end
