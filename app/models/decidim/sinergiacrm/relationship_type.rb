# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    # A value of the SinergiaCRM dropdown list of contact relationship types.
    class RelationshipType < ApplicationRecord
      belongs_to :organization, foreign_key: "decidim_organization_id", class_name: "Decidim::Organization"

      validates :key, presence: true, uniqueness: { scope: :organization }

      def self.ransackable_attributes(_auth_object = nil)
        %w(key name synced_at)
      end

      def self.ransackable_associations(_auth_object = nil)
        []
      end
    end
  end
end
