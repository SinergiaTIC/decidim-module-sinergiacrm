# Decidim SinergiaCRM integration module

[![[CI] Lint](https://github.com/SinergiaTIC/decidim-module-sinergiacrm/actions/workflows/lint.yml/badge.svg)](https://github.com/SinergiaTIC/decidim-module-sinergiacrm/actions/workflows/lint.yml)
[![[CI] Test](https://github.com/SinergiaTIC/decidim-module-sinergiacrm/actions/workflows/test.yml/badge.svg)](https://github.com/SinergiaTIC/decidim-module-sinergiacrm/actions/workflows/test.yml)

This module provides certain integrations in order to use [SinergiaCRM](https://www.sinergiatic.org/sinergiacrm/) with Decidim.

## Features

- Participants can log in with their SinergiaCRM Portal account (OAuth2 authorization code flow).
- Optionally, the standard login can be replaced with a big SinergiaCRM button, keeping the email and password form available for administrators.
- Contacts, membership types and projects are synchronized from SinergiaCRM and listed in their own section in the admin panel. Contacts can be searched, filtered and sorted.
- The synchronization can be started from the admin panel or scheduled with a rake task.
- Participants can be verified with their SinergiaCRM relationships, so the permissions of the components can be restricted by membership type or by project.

## Requirements

The OAuth2 integration requires a portal client in SinergiaCRM:

1. Log in to SinergiaCRM as an administrator.
2. Go to **Administration**, open **OAuth2 Clients** and choose **New Portal Client (Authorization Code)**.
3. Set the **Redirect URL** to `https://YOUR_DECIDIM_HOST/users/auth/sinergia_crm/callback`. It must match exactly.
4. For a confidential client, check **Is Confidential** and define a secret. Copy it before saving, as it cannot be recovered afterwards.
5. Save the client and use its UUID as `SINERGIA_CRM_CLIENT_ID`.

Contacts and organizations must have the portal access enabled in SinergiaCRM to be able to log in.

The synchronization uses the SinergiaCRM API V8 and requires a second OAuth2 client with the `client_credentials` grant type. Create it in **OAuth2 Clients** as well, and use its UUID as `SINERGIA_CRM_API_CLIENT_ID` and its secret as `SINERGIA_CRM_API_CLIENT_SECRET`.

The user assigned to this client needs read access to the `Contacts`, `stic_Contacts_Relationships` and `Project` modules.

## Installation

Add this line to your application's Gemfile:

```ruby
gem "decidim-sinergiacrm", git: "https://github.com/SinergiaTIC/decidim-module-sinergiacrm"
```

And then execute:

```bash
bundle
bin/rails decidim:upgrade
bin/rails db:migrate
```

Depending on your Decidim version, you can choose the corresponding version to ensure compatibility:

| Version | Compatible Decidim versions |
|---------|-----------------------------|
| 0.1.x   | 0.32.x                      |

## Configuration

By default, the module is configured to read the configuration from ENV variables.

Currently, the following ENV variables are supported:

| ENV variable | Description | Default value |
| ------------ | ----------- |-------|
| SINERGIA_CRM_SITE | Base URL of the SinergiaCRM instance. Required for the login and for the synchronization. | |
| SINERGIA_CRM_CLIENT_ID | UUID of the OAuth2 portal client. Required to enable the login. | |
| SINERGIA_CRM_CLIENT_SECRET | Secret of the OAuth2 portal client. Leave it empty for public (non confidential) clients. | |
| SINERGIA_CRM_AUTHORIZE_URL | **Optional**, path of the authorization endpoint. | `/index.php?entryPoint=sticPortalLogin` |
| SINERGIA_CRM_TOKEN_URL | **Optional**, path of the token endpoint. | `/index.php?entryPoint=sticPortalOAuthToken` |
| SINERGIA_CRM_ICON | **Optional**, defaults to the SinergiaCRM logo. If you want to override it, place the image under your `app/packs/images/my-icon.png` and reference it here as `media/images/my-icon.png`. | `media/images/sinergiacrm-icon.png` |
| SINERGIA_CRM_OVERRIDE_LOGIN | If true, replaces the standard login with a big SinergiaCRM button. | `false` |
| SINERGIA_CRM_API_CLIENT_ID | UUID of the OAuth2 client of the API. Required to enable the synchronization. | |
| SINERGIA_CRM_API_CLIENT_SECRET | Secret of the OAuth2 client of the API. Required to enable the synchronization. | |
| SINERGIA_CRM_API_PAGE_SIZE | **Optional**, number of records requested to the API per page. | `100` |

The login button is only available when both `SINERGIA_CRM_SITE` and `SINERGIA_CRM_CLIENT_ID` are present.

The synchronization is only available when `SINERGIA_CRM_SITE`, `SINERGIA_CRM_API_CLIENT_ID` and `SINERGIA_CRM_API_CLIENT_SECRET` are present. Otherwise the admin panel shows a warning instead of the synchronization button.

### First login

SinergiaCRM only provides the email of the person logging in. As the name is not provided, participants are asked to complete their profile (name and nickname) and to confirm their email the first time they log in.

### Overriding the standard login

With `SINERGIA_CRM_OVERRIDE_LOGIN=true`, the login shows an introductory text and a big "Log in with SinergiaCRM" button. The email and password form is hidden behind an "Administration access" button, so administrators can still log in.

It only applies to the organizations that have the SinergiaCRM provider enabled. The texts can be changed by overriding the `decidim.sinergiacrm.login` translation keys.

Decidim caches the login buttons, so clear the cache after changing this setting:

```bash
bin/rails runner "Rails.cache.clear"
```

## Synchronization

The module copies this data from SinergiaCRM, separately for each organization:

- Projects.
- Contact relationships with their type, status and dates, together with their contacts.
- Relationship types, shown as membership types in the admin panel.

Contact relationships with the `decidim_excluded` field checked in SinergiaCRM are not copied.

Every synchronization is a full one, so the records deleted in SinergiaCRM are also deleted in Decidim. It runs in background jobs.

To start it, use the "Synchronize all with SinergiaCRM" button in the SinergiaCRM section of the admin panel, or run this task:

```bash
bin/rails decidim_sinergiacrm:sync
```

The task synchronizes all the organizations, so it can be scheduled, for example every night with cron:

```cron
0 3 * * * cd /path/to/your/app && RAILS_ENV=production bin/rails decidim_sinergiacrm:sync
```

A single contact can be synchronized with the "Synchronize" action in the contacts list.

## Verifications

The module adds three verification methods based on the synchronized data:

| Verification | Participants are authorized when their contact has |
| ------------ | -------------------------------------------------- |
| SinergiaCRM Membership | At least one active relationship. |
| SinergiaCRM Projects | An active relationship in any of the selected projects. |
| SinergiaCRM Membership Types | An active relationship of any of the selected membership types. |

Enable them for the organization in the available authorizations of the system panel.

Projects and membership types are selected in the permissions of each component. Several of them can be selected. If none is selected, any active relationship is enough. When an action requires both verifications, each one is checked separately.

Participants must log in with SinergiaCRM to get verified, as their contact is found through that login.

The relationships are checked on every action, so the changes made in SinergiaCRM apply after the next synchronization.

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/SinergiaTIC/decidim-module-sinergiacrm.

### Developing

To start contributing to this project, first:

- Install the basic dependencies (such as Ruby, Node.js and PostgreSQL)
- Clone this repository

Decidim's main repository also provides a Docker configuration file if you
prefer to use Docker instead of installing the dependencies locally on your
machine.

You can create the development app by running the following commands after
cloning this project:

```bash
bundle
DATABASE_USERNAME=<username> DATABASE_PASSWORD=<password> bundle exec rake development_app
```

Note that the database user has to have rights to create and drop a database in
order to create the development app database.

Then to test how the module works in Decidim, start the development server from
the root of the module:

```bash
DATABASE_USERNAME=<username> DATABASE_PASSWORD=<password> bin/dev
```

In case you are using [rbenv](https://github.com/rbenv/rbenv) and have the
[rbenv-vars](https://github.com/rbenv/rbenv-vars) plugin installed for it, you
can add the environment variables to the root directory of the project in a file
named `.rbenv-vars`. If these are defined for the environment, you can omit
defining these in the commands shown above.

#### Code Styling

Please follow the code styling defined by the different linters that ensure we
are all talking with the same language collaborating on the same project. This
project is set to follow the same rules that Decidim itself follows.

[Rubocop](https://rubocop.org/) linter is used for the Ruby language,
[ERB Lint](https://github.com/Shopify/erb_lint) for the views, and
[ESLint](https://eslint.org/) and [Stylelint](https://stylelint.io/) for the
JavaScript and the stylesheets.

You can run the code styling checks by running the following commands from the
console:

```bash
bundle exec rubocop
bundle exec erb_lint --lint-all
npm run lint
npm run stylelint
```

To ease up following the style guide, you should install the plugin to your
favorite editor, such as:

- Visual Studio Code - [RuboCop for Visual Studio Code](https://github.com/rubocop/vscode-rubocop)

### Testing

To run the tests, run the following in the gem development path:

```bash
bundle
DATABASE_USERNAME=<username> DATABASE_PASSWORD=<password> bundle exec rake test_app
DATABASE_USERNAME=<username> DATABASE_PASSWORD=<password> bundle exec rspec
```

Note that the database user has to have rights to create and drop a database in
order to create the dummy test app database.

In case you are using [rbenv](https://github.com/rbenv/rbenv) and have the
[rbenv-vars](https://github.com/rbenv/rbenv-vars) plugin installed for it, you
can add these environment variables to the root directory of the project in a
file named `.rbenv-vars`. In this case, you can omit defining these in the
commands shown above.

## License

See [LICENSE-AGPLv3.txt](LICENSE-AGPLv3.txt).
