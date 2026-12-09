namespace :hookrelay do
  namespace :phase6 do
    desc "Seed a disposable terminal delivery cohort in development"
    task seed_monitoring_fixture: :environment do
      abort "Monitoring fixtures are development-only" unless Rails.env.development?

      workspace = Workspace.find_by(name: "Local Development")
      abort "Run the development database seed first" unless workspace

      deep = ENV["PHASE6_MONITORING_FIXTURE"] == "deep"
      application = Deliveries::MonitoringFixture.new(workspace, deep: deep).call
      puts "Monitoring fixture application #{application.id} (#{deep ? 'deep' : 'ordinary'})"
    end
  end
end
