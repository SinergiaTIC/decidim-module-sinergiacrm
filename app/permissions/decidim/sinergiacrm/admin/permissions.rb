# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Admin
      class Permissions < Decidim::DefaultPermissions
        def permissions
          return permission_action if permission_action.scope != :admin
          return permission_action unless user&.admin? && user.admin_terms_accepted?
          return permission_action unless permission_action.subject == :sinergiacrm

          case permission_action.action
          when :read
            allow!
          when :sync
            toggle_allow(Decidim::Sinergiacrm.api[:enabled])
          end

          permission_action
        end
      end
    end
  end
end
