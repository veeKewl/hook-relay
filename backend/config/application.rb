require_relative "boot"

require "rails"
require_relative "../app/middleware/event_publish_body"
require_relative "../app/middleware/production_admission"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
require "action_mailbox/engine"
require "action_text/engine"
require "action_view/railtie"
require "action_cable/engine"
# require "rails/test_unit/railtie"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Backend
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true
    config.middleware.insert_before 0, EventPublishBody
    config.middleware.insert_before EventPublishBody, ProductionAdmission

    # Store all timestamps in UTC regardless of the server's local time zone.
    config.time_zone = "UTC"
    config.active_record.default_timezone = :utc

    # Background jobs (webhook delivery, retries) run through Sidekiq/Redis.
    config.active_job.queue_adapter = :sidekiq

    # SQL (not Ruby) schema format: the Ruby dumper silently drops
    # Postgres-specific index features (partial index WHERE clauses), which
    # this schema relies on (see Application's per-workspace, active-only
    # name uniqueness). structure.sql round-trips these faithfully.
    config.active_record.schema_format = :sql
  end
end
