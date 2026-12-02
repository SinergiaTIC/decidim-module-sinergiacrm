# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Verifications
      # Same verification as SinergiacrmMembership, the relationship types are checked by the action authorizer.
      class SinergiacrmRelationshipTypes < SinergiacrmMembership
      end
    end
  end
end
