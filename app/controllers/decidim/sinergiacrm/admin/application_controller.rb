# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Admin
      # This controller is the abstract class from which all other controllers of
      # this engine inherit.
      class ApplicationController < Decidim::Admin::ApplicationController
        layout "decidim/admin/sinergiacrm"

        add_breadcrumb_item_from_menu :admin_sinergiacrm_menu

        protected

        def permission_class_chain
          [::Decidim::Sinergiacrm::Admin::Permissions] + super
        end
      end
    end
  end
end
