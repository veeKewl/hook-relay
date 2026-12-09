module Deliveries
  class FailedDeliveriesQuery
    attr_reader :filters, :status, :event_type, :search

    def initialize(workspace, params)
      @workspace = workspace
      @filters = ReportFilters.new(workspace, params)
      @status = params[:status].presence
      @event_type = params[:event_type].presence
      raw_search = params[:search]
      @search = raw_search.strip.downcase.presence if raw_search.is_a?(String)
      if (status && !status.in?(%w[failed replay_in_progress])) ||
          (event_type && !EventType::CATALOG.include?(event_type)) ||
          (raw_search && !raw_search.is_a?(String)) || (search && !search.match?(ReplayConfirmation::UUID))
        raise ReadPage::Invalid, "Supply a valid status, event type, or exact delivery or event ID"
      end
    end

    def scope
      base = filters.deliveries.where(last_terminal_failed_at: filters.interval)
      failed = base.where(status: "failed")
      replays = base.where(status: %w[pending processing]).where.not(current_replay_item_id: nil)
      result = case status
      when "failed" then failed
      when "replay_in_progress" then replays
      else failed.or(replays)
      end

      result = result.joins(:event).where(events: { event_type: }) if event_type
      if search
        unless @workspace.deliveries.exists?(id: search) || @workspace.events.exists?(id: search)
          raise ActiveRecord::RecordNotFound
        end
        result = result.where("deliveries.id = ? OR deliveries.event_id = ?", search, search)
      end
      result.includes(:application, :event, :webhook_endpoint)
    end

    def keys
      [ "failed_deliveries", *filters.keys, status, event_type, search ]
    end
  end
end
