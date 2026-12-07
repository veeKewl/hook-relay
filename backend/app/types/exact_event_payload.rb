class ExactEventPayload < ActiveRecord::Type::Json
  def type
    :jsonb
  end

  def deserialize(value)
    return value unless value.is_a?(String)

    JSON.parse(value, decimal_class: JSON::Fragment)
  end

  def changed_in_place?(raw_old_value, new_value)
    serialize(deserialize(raw_old_value)) != serialize(new_value)
  end
end
