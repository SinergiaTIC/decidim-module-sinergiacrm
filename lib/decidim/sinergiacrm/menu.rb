# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    class Menu
      def self.register_admin_menu!
        Decidim.menu :admin_menu do |menu|
          menu.add_item :sinergiacrm,
                        I18n.t("menu.sinergiacrm", scope: "decidim.admin"),
                        decidim_admin_sinergiacrm.root_path,
                        icon_name: "team-line",
                        position: 5.5,
                        active: is_active_link?(decidim_admin_sinergiacrm.root_path, :inclusive),
                        # Rendered by every admin controller, so the permissions of the module are passed
                        if: allowed_to?(:read, :sinergiacrm, {}, [Decidim::Sinergiacrm::Admin::Permissions])
        end
      end

      def self.register_admin_sinergiacrm_menu!
        Decidim.menu :admin_sinergiacrm_menu do |menu|
          menu.add_item :contacts,
                        I18n.t("menu.contacts", scope: "decidim.sinergiacrm.admin"),
                        decidim_admin_sinergiacrm.contacts_path,
                        icon_name: "user-line",
                        active: (
                          is_active_link?(decidim_admin_sinergiacrm.contacts_path) ||
                            is_active_link?(decidim_admin_sinergiacrm.root_path)
                        ) && !is_active_link?(decidim_admin_sinergiacrm.relationship_types_path) &&
                                !is_active_link?(decidim_admin_sinergiacrm.projects_path),
                        if: allowed_to?(:read, :sinergiacrm)

          menu.add_item :relationship_types,
                        I18n.t("menu.relationship_types", scope: "decidim.sinergiacrm.admin"),
                        decidim_admin_sinergiacrm.relationship_types_path,
                        icon_name: "list-check",
                        active: is_active_link?(decidim_admin_sinergiacrm.relationship_types_path, :inclusive),
                        if: allowed_to?(:read, :sinergiacrm)

          menu.add_item :projects,
                        I18n.t("menu.projects", scope: "decidim.sinergiacrm.admin"),
                        decidim_admin_sinergiacrm.projects_path,
                        icon_name: "folder-line",
                        active: is_active_link?(decidim_admin_sinergiacrm.projects_path, :inclusive),
                        if: allowed_to?(:read, :sinergiacrm)
        end
      end
    end
  end
end
