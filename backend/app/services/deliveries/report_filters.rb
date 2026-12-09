require "date"

module Deliveries
  class ReportFilters
    attr_reader :application, :endpoint, :start_date, :end_date

    def initialize(workspace, params)
      @workspace = workspace
      @application = ReadPage.find_filter(workspace.applications, params[:application_id])
      @endpoint = ReadPage.find_filter(workspace.webhook_endpoints, params[:webhook_endpoint_id])
      if application && endpoint && endpoint.application_id != application.id
        raise ReadPage::Invalid, "The endpoint does not belong to the selected application"
      end

      start_value, end_value = params.values_at(:start_date, :end_date)
      if start_value.nil? && end_value.nil?
        @end_date = Time.current.utc.to_date
        @start_date = @end_date - 13
      else
        @start_date = date(start_value)
        @end_date = date(end_value)
        unless (@end_date - @start_date).between?(0, 89)
          raise ReadPage::Invalid, "Choose a date range of up to 90 UTC calendar days"
        end
      end
    end

    def deliveries
      scope = @workspace.deliveries
      scope = scope.where(application_id: application.id) if application
      scope = scope.where(webhook_endpoint_id: endpoint.id) if endpoint
      scope
    end

    def events
      scope = @workspace.events.where(created_at: interval)
      scope = scope.where(application_id: application.id) if application
      scope = scope.where(id: deliveries.reselect(:event_id)) if endpoint
      scope
    end

    def interval
      midnight(start_date)...midnight(end_date + 1)
    end

    def keys
      [ application&.id, endpoint&.id, start_date.iso8601, end_date.iso8601 ]
    end

    private

    def date(value)
      raise ArgumentError unless value.is_a?(String) && value.match?(/\A\d{4}-\d{2}-\d{2}\z/)

      Date.iso8601(value)
    rescue ArgumentError
      raise ReadPage::Invalid, "Supply both dates as YYYY-MM-DD"
    end

    def midnight(value)
      Time.utc(value.year, value.month, value.day)
    end
  end
end
