# frozen_string_literal: true

require "spec_helper"

module Decidim::Sinergiacrm::Admin
  describe Permissions do
    subject { described_class.new(user, permission_action, context).permissions.allowed? }

    let(:organization) { create(:organization) }
    let(:context) { { current_organization: organization } }
    let(:action_name) { :read }
    let(:action) { { scope: :admin, action: action_name, subject: :sinergiacrm } }
    let(:permission_action) { Decidim::PermissionAction.new(**action) }

    context "when user is admin" do
      let(:user) { create(:user, :admin, organization:) }

      it { is_expected.to be_truthy }

      context "when the API is disabled" do
        before { allow(Decidim::Sinergiacrm).to receive(:api).and_return(Decidim::Sinergiacrm.api.merge(enabled: false)) }

        it { is_expected.to be_truthy }
      end

      context "when scope is not admin" do
        let(:action) { { scope: :foo, action: :read, subject: :sinergiacrm } }

        it_behaves_like "permission is not set"
      end

      context "when subject is not sinergiacrm" do
        let(:action) { { scope: :admin, action: :read, subject: :foo } }

        it_behaves_like "permission is not set"
      end

      context "when action is unknown" do
        let(:action_name) { :destroy }

        it_behaves_like "permission is not set"
      end

      context "when action is sync" do
        let(:action_name) { :sync }

        it { is_expected.to be_truthy }

        context "when the API is disabled" do
          before { allow(Decidim::Sinergiacrm).to receive(:api).and_return(Decidim::Sinergiacrm.api.merge(enabled: false)) }

          it { is_expected.to be_falsey }
        end
      end
    end

    context "when user is admin but has not accepted the admin terms" do
      let(:user) { create(:user, :admin, organization:, admin_terms_accepted_at: nil) }

      it_behaves_like "permission is not set"

      context "when action is sync" do
        let(:action_name) { :sync }

        it_behaves_like "permission is not set"
      end
    end

    context "when user is not admin" do
      let(:user) { create(:user, organization:) }

      it_behaves_like "permission is not set"

      context "when action is sync" do
        let(:action_name) { :sync }

        it_behaves_like "permission is not set"
      end
    end

    context "when there is no user" do
      let(:user) { nil }

      it_behaves_like "permission is not set"
    end
  end
end
