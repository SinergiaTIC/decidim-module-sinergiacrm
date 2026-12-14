# frozen_string_literal: true

require "decidim/dev"

ENV["ENGINE_ROOT"] = File.dirname(__dir__)
ENV["NODE_ENV"] ||= "test"

# Enable the SinergiaCRM login provider for tests, ignoring any local configuration
ENV.delete_if { |name, _value| name.start_with?("SINERGIA_CRM_") }
ENV["SINERGIA_CRM_SITE"] = "https://crm.example.org"
ENV["SINERGIA_CRM_CLIENT_ID"] = "sinergiacrm-test-client-id"
ENV["SINERGIA_CRM_CLIENT_SECRET"] = "sinergiacrm-test-client-secret"
ENV["SINERGIA_CRM_API_CLIENT_ID"] = "sinergiacrm-test-api-client-id"
ENV["SINERGIA_CRM_API_CLIENT_SECRET"] = "sinergiacrm-test-api-client-secret"

Decidim::Dev.dummy_app_path = File.expand_path(File.join(__dir__, "decidim_dummy_app"))

require "decidim/dev/test/base_spec_helper"

# Chrome 158 rejects the "*" origin that Capybara 3.40 sends to Storage.clearDataForOrigin, so the base
# Selenium reset is used. Remove it when the fix is released in decidim-dev
# (https://github.com/decidim/decidim/pull/18202) or in Capybara (https://github.com/teamcapybara/capybara/pull/2868).
Capybara::Selenium::Driver::ChromeDriver.class_eval do
  def reset!
    return unless @browser

    switch_to_window(window_handles.first)
    window_handles.slice(1..).each { |win| close_window(win) }
    super
  end
end
