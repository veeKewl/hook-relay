module Deliveries
  class ReadPage
    class Invalid < StandardError; end
    RESOURCE_ID = /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i

    def self.find_filter(scope, id)
      return if id.nil? || id == ""
      raise Invalid, "Select a valid resource ID" unless id.is_a?(String) && id.match?(RESOURCE_ID)

      scope.find(id)
    end

    def initialize(scope, columns:, direction:, context:, cursor:, limit:)
      @scope = scope
      @columns = columns
      @direction = direction
      @context = context
      @cursor = cursor
      @limit = limit.nil? ? 25 : Integer(limit.to_s, 10)
      raise Invalid, "Page size must be from 1 to 100" unless @limit.between?(1, 100)
    rescue ArgumentError
      raise Invalid, "Supply a valid page size"
    end

    def call
      columns = @columns.map { |name| @scope.klass.arel_table[name] }
      ascending = @direction == "asc"
      scope = @scope.reorder(*columns.map { |column| ascending ? column.asc : column.desc })
      if @cursor
        token = @cursor.is_a?(String) && @cursor.bytesize <= 2048 && verifier.verified(@cursor)
        raise Invalid, "This cursor is invalid for the selected filters" unless token && token["context"] == @context

        keys = token.fetch("keys")
        predicates = columns.each_index.map do |index|
          column = columns.fetch(index)
          value = keys.fetch(index)
          boundary = ascending ? column.gt(value) : column.lt(value)
          columns.take(index).zip(keys).reduce(boundary) do |conditions, (previous_column, previous_value)|
            previous_column.eq(previous_value).and(conditions)
          end
        end
        scope = scope.where(predicates.reduce(&:or))
      end
      rows = scope.limit(@limit + 1).to_a
      rows, extra = rows.first(@limit), rows.length > @limit
      cursor = if extra
        keys = @columns.map do |column|
          value = rows.last.public_send(column)
          value.respond_to?(:iso8601) ? value.iso8601(6) : value
        end
        verifier.generate({ "context" => @context, "keys" => keys })
      end
      { data: rows, meta: { next_cursor: cursor, limit: @limit } }
    end

    private

    def verifier
      Rails.application.message_verifier("delivery-read-cursor")
    end
  end
end
