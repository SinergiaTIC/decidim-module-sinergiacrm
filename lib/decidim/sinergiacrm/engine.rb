# frozen_string_literal: true

require "rails"
require "decidim/core"
require "decidim/verifications"
require "deface"
require "omniauth/strategies/sinergia_crm"

module Decidim
  module Sinergiacrm
    # This is the engine that runs on the public interface of sinergiacrm.
    class Engine < ::Rails::Engine
      isolate_namespace Decidim::Sinergiacrm

      initializer "decidim_sinergiacrm.shakapacker.assets_path" do
        Decidim.register_assets_path File.expand_path("app/packs", root)
      end

      initializer "decidim_sinergiacrm.omniauth" do
        next unless Decidim::Sinergiacrm.omniauth[:enabled]

        Decidim.omniauth_providers[:sinergia_crm] = {
          enabled: true,
          icon_path: Decidim::Sinergiacrm.omniauth[:icon_path]
        }

        Rails.application.config.middleware.use OmniAuth::Builder do
          provider :sinergia_crm,
                   Decidim::Sinergiacrm.omniauth[:client_id],
                   Decidim::Sinergiacrm.omniauth[:client_secret],
                   client_options: {
                     site: Decidim::Sinergiacrm.omniauth[:site],
                     authorize_url: Decidim::Sinergiacrm.omniauth[:authorize_url],
                     token_url: Decidim::Sinergiacrm.omniauth[:token_url]
                   }
        end
      end

      initializer "decidim_sinergiacrm.authorizations" do
        Decidim::Verifications.register_workflow(:sinergiacrm_membership) do |workflow|
          workflow.form = "Decidim::Sinergiacrm::Verifications::SinergiacrmMembership"
          workflow.icon = "user-star-line"
          workflow.action_authorizer = "Decidim::Sinergiacrm::Verifications::ActionAuthorizer"
        end

        Decidim::Verifications.register_workflow(:sinergiacrm_projects) do |workflow|
          workflow.form = "Decidim::Sinergiacrm::Verifications::SinergiacrmProjects"
          workflow.icon = "folder-line"
          workflow.action_authorizer = "Decidim::Sinergiacrm::Verifications::ActionAuthorizer"

          workflow.options do |options|
            options.attribute :projects, type: :string
          end
        end

        Decidim::Verifications.register_workflow(:sinergiacrm_relationship_types) do |workflow|
          workflow.form = "Decidim::Sinergiacrm::Verifications::SinergiacrmRelationshipTypes"
          workflow.icon = "price-tag-3-line"
          workflow.action_authorizer = "Decidim::Sinergiacrm::Verifications::ActionAuthorizer"

          workflow.options do |options|
            options.attribute :relationship_types, type: :string
          end
        end
      end
    end
  end
end
