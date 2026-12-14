# frozen_string_literal: true

require "decidim/sinergiacrm/menu"

module Decidim
  module Sinergiacrm
    # This is the engine that runs on the admin interface of sinergiacrm.
    class AdminEngine < ::Rails::Engine
      isolate_namespace Decidim::Sinergiacrm::Admin

      paths["db/migrate"] = nil
      paths["lib/tasks"] = nil

      routes do
        extend Decidim::Routes::LocaleRedirects

        constraints(->(request) { Decidim::Admin::OrganizationDashboardConstraint.new(request).matches? }) do
          resources :contacts, only: [:index, :show] do
            resource :synchronization, only: :create
          end
          resources :relationship_types, only: :index
          resources :projects, only: :index
          resource :synchronization, only: :create

          root to: "contacts#index"
        end
      end

      initializer "decidim_sinergiacrm_admin.mount_routes" do
        Decidim::Core::Engine.routes do
          extend Decidim::Routes::LocaleRedirects

          scope "/:locale", **locale_scope_options do
            mount Decidim::Sinergiacrm::AdminEngine, at: "/admin/sinergiacrm", as: "decidim_admin_sinergiacrm"
          end
        end
      end

      initializer "decidim_sinergiacrm_admin.menu" do
        Decidim::Sinergiacrm::Menu.register_admin_menu!
        Decidim::Sinergiacrm::Menu.register_admin_sinergiacrm_menu!
      end

      def load_seed
        nil
      end
    end
  end
end
