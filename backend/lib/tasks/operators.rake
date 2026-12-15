require "io/console"

namespace :operators do
  desc "Create a production workspace with no interim token"
  task create_workspace: :environment do
    abort "Use the development seeds outside production" unless Rails.env.production?

    workspace = operator_maintenance.create_workspace!(ENV.fetch("NAME"))
    puts "Workspace created: #{workspace.id}"
  end

  desc "Provision a named operator and optional workspace membership"
  task provision: :environment do
    operator = operator_maintenance.provision!(ENV.fetch("EMAIL"), operator_password, workspace: operator_workspace)
    puts "Operator provisioned: #{operator.id}"
  end

  desc "Grant an operator workspace membership"
  task grant_workspace: :environment do
    operator_maintenance.grant_membership!(managed_operator, operator_workspace(required: true))
  end

  desc "Revoke an operator workspace membership"
  task revoke_workspace: :environment do
    operator_maintenance.revoke_membership!(managed_operator, operator_workspace(required: true))
  end

  desc "Grant or revoke the infrastructure maintainer role (GRANTED=1 or GRANTED=0)"
  task operations_grant: :environment do
    granted = { "1" => true, "0" => false }.fetch(ENV.fetch("GRANTED"))
    operator_maintenance.set_operations_grant!(managed_operator, granted:)
  end

  desc "Disable an operator and revoke their sessions"
  task disable: :environment do
    operator_maintenance.disable!(managed_operator)
  end

  desc "Reset an operator password and revoke their sessions"
  task reset_password: :environment do
    operator_maintenance.reset_password!(managed_operator, operator_password)
  end

  desc "Invalidate restored operator sessions before starting the API"
  task invalidate_sessions: :environment do
    puts "Sessions invalidated: #{operator_maintenance.invalidate_sessions!}"
  end

  def operator_maintenance
    Operators::Maintenance.new(actor_id: ENV.fetch("MAINTAINER_ID"))
  end

  def operator_workspace(required: false)
    id = ENV["WORKSPACE_ID"].presence
    return if id.nil? && !required

    Workspace.find(id)
  end

  def managed_operator
    Operator.find(ENV.fetch("OPERATOR_ID"))
  end

  def operator_password
    console = IO.console
    abort "Run the password operation from a protected interactive terminal" unless console

    console.print "New operator password: "
    password = console.noecho(&:gets)&.chomp
    console.puts
    console.print "Confirm operator password: "
    confirmation = console.noecho(&:gets)&.chomp
    console.puts
    abort "Passwords differ" if password.nil? || password != confirmation

    password
  end
end
