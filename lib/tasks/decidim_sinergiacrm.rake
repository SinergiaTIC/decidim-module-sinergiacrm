# frozen_string_literal: true

namespace :decidim_sinergiacrm do
  desc "Enqueues the synchronization of projects, contact relationships and relationship types from SinergiaCRM for every organization"
  task sync: :environment do
    unless Decidim::Sinergiacrm.api[:enabled]
      puts "The SinergiaCRM API is not configured, nothing to synchronize"
      next
    end

    Decidim::Organization.find_each do |organization|
      Decidim::Sinergiacrm::SyncAllJob.perform_later(organization)
    end
  end
end
