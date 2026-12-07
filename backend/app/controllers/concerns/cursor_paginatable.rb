module CursorPaginatable
  extend ActiveSupport::Concern

  DEFAULT_LIMIT = 25
  MAX_LIMIT = 100

  private

  def clamp_limit(raw_limit)
    return DEFAULT_LIMIT if raw_limit.blank?

    raw_limit.to_i.clamp(1, MAX_LIMIT)
  end

  def sanitize_like(value)
    value.to_s.gsub(/[%_\\]/) { |char| "\\#{char}" }
  end

  def encode_cursor(record)
    Base64.urlsafe_encode64({ created_at: record.created_at.iso8601(6), id: record.id }.to_json)
  end

  def apply_cursor(scope, cursor)
    decoded = JSON.parse(Base64.urlsafe_decode64(cursor))
    table = scope.table_name
    scope.where(
      "(#{table}.created_at, #{table}.id) > (?, ?)",
      decoded["created_at"], decoded["id"]
    )
  rescue ArgumentError, JSON::ParserError
    scope
  end

  def paginate_cursor(scope, cursor:, limit:)
    scope = apply_cursor(scope, cursor) if cursor.present?

    clamped_limit = clamp_limit(limit)
    records = scope.limit(clamped_limit + 1).to_a
    has_more = records.length > clamped_limit
    records = records.first(clamped_limit)

    { records: records, next_cursor: has_more ? encode_cursor(records.last) : nil, limit: clamped_limit }
  end
end
