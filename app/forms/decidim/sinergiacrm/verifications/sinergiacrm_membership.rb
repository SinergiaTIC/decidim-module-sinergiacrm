# frozen_string_literal: true

module Decidim
  module Sinergiacrm
    module Verifications
      # Verifies the participants whose SinergiaCRM contact is synchronized in the organization.
      class SinergiacrmMembership < Decidim::AuthorizationHandler
        validate :contact_found

        def metadata
          super.merge(contact_id: contact&.sinergiacrm_id)
        end

        # Never nil: the core looks for conflicts by this value, also among the authorizations without it.
        def unique_id
          Digest::SHA256.hexdigest("#{handler_name}-#{contact&.sinergiacrm_id}-#{Rails.application.secret_key_base}")
        end

        def to_partial_path
          "decidim/sinergiacrm/verifications/form"
        end

        private

        def contact_found
          errors.add(:base, I18n.t("decidim.sinergiacrm.verifications.errors.contact_not_found")) unless contact
        end

        # The portal identity uid is "<portal type>:<uuid>", only contacts can be verified.
        def contact
          return @contact if defined?(@contact)
          return @contact = nil unless user

          uid = user.identities.where(provider: "sinergia_crm").pluck(:uid).find { |value| value.start_with?("Contacts:") }
          @contact = uid && Decidim::Sinergiacrm::Contact.find_by(organization: user.organization, sinergiacrm_id: uid.delete_prefix("Contacts:"))
        end
      end
    end
  end
end
