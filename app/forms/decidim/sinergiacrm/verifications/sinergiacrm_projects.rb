# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Verifications
      # Same verification as SinergiacrmMembership, the projects are checked by the action authorizer.
      class SinergiacrmProjects < SinergiacrmMembership
      end
    end
  end
end
