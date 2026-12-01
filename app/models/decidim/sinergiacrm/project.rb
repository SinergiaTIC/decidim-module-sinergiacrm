# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    # A project synchronized from SinergiaCRM.
    class Project < ApplicationRecord
      belongs_to :organization, class_name: "Decidim::Organization", foreign_key: "decidim_organization_id"

      has_many :contact_relationships, class_name: "Decidim::Sinergiacrm::ContactRelationship", dependent: :nullify

      validates :sinergiacrm_id, presence: true, uniqueness: { scope: :decidim_organization_id }

      def self.ransackable_attributes(_auth_object = nil)
        %w(name sinergiacrm_id synced_at)
      end

      def self.ransackable_associations(_auth_object = nil)
        []
      end
    end
  end
end
