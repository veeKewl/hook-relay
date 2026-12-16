namespace :production do
  namespace :benchmark do
    desc "Prepare a synthetic benchmark integration in an isolated rehearsal"
    task prepare: :environment do
      abort "Rehearsal mode is required." unless ENV["HOOKRELAY_REHEARSAL"] == "1"
      hostname = ENV["RECEIVER_HOST"]
      abort "Set RECEIVER_HOST=receiver.hookrelay.test for the isolated receiver." unless hostname == "receiver.hookr" \
"elay.test"

      token_path = Pathname.new(ENV.fetch("TOKEN_PATH"))
      unless token_path.absolute? && token_path.parent.realpath == Pathname.new("/rehearsal-secrets").realpath
        abort "Set TOKEN_PATH to a new path inside /rehearsal-secrets."
      end

      event_type = "task.completed"
      File.open(token_path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |output|
        data = Application.transaction do
          label = "Phase 7 benchmark #{SecureRandom.hex(6)}"
          workspace = Workspace.create!(name: label, api_token: SecureRandom.hex(32))
          application = workspace.applications.create!(name: label, environment: "staging", status: "active",
            supported_event_types: [ event_type ])
          key = ApplicationApiKey.generate_for(application, label: "Isolated benchmark publisher")
          secrets = %w[/first /second].to_h do |path|
            endpoint = application.webhook_endpoints.create!(name: "Synthetic #{path.delete_prefix('/')}",
              destination_url: "https://#{hostname}#{path}")
            EventSubscription.create!(webhook_endpoint: endpoint, event_type:)
            [ path, endpoint.plaintext_secret ]
          end
          { application_id: application.id, api_key: key.plaintext_token, signing_secrets: secrets, event_type: }
        end
        output.puts(JSON.generate(data))
      end
    end

    desc "Seed a disposable reporting cohort and named operator in the production rehearsal"
    task history: :environment do
      abort "Production rehearsal mode is required." unless Rails.env.production? && ENV["HOOKRELAY_REHEARSAL"] == "1"
      token_path = Pathname.new(ENV.fetch("TOKEN_PATH"))
      unless token_path.absolute? && token_path.parent.realpath == Pathname.new("/rehearsal-secrets").realpath
        abort "Set TOKEN_PATH to a new path inside /rehearsal-secrets."
      end

      File.open(token_path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |output|
        label = SecureRandom.hex(6)
        workspace = Workspace.create!(name: "Phase 7 history rehearsal #{label}")
        email = "history-#{label}@example.test"
        password = SecureRandom.hex(20)
        Operators::Maintenance.new(actor_id: "history-rehearsal").provision!(email, password, workspace:)
        applications = [ false, true ].map do |deep|
          application = Deliveries::MonitoringFixture.new(workspace, deep:).call
          endpoint = application.webhook_endpoints.find_by!(name: "Fixture endpoint 2")
          { id: application.id, name: application.name, endpoint_id: endpoint.id, created_at: application.created_at }
        end
        output.puts(JSON.generate(email:, password:, applications:))
      end
    end

    desc "Summarize accepted events and delivery starts for a synthetic benchmark application"
    task report: :environment do
      abort "Rehearsal mode is required." unless ENV["HOOKRELAY_REHEARSAL"] == "1"
      application = Application.find(ENV.fetch("APPLICATION_ID"))
      unless application.name.start_with?("Phase 7 benchmark ") && application.workspace.name == application.name
        abort "Use the application ID from the isolated benchmark fixture."
      end

      delivery = application.deliveries
      starts = delivery.joins(:attempts).where(delivery_attempts: { attempt_number: 1 })
      elapsed = "EXTRACT(EPOCH FROM delivery_attempts.started_at - deliveries.created_at)"
      p95_start_seconds = starts.pick(Arel.sql("percentile_cont(0.95) WITHIN GROUP (ORDER BY #{elapsed})"))
      puts JSON.generate(
        application_id: application.id, accepted_events: application.events.count,
        deliveries_by_status: delivery.group(:status).count, initial_deliveries_started: starts.count,
        p95_start_seconds:, initial_starts_within_10_seconds: starts.where("#{elapsed} <= 10").count
      )
    end
  end
end
