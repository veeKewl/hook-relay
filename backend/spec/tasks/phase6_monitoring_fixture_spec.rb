require "rails_helper"

RSpec.describe Deliveries::MonitoringFixture do
  it "rejects fixture generation outside development" do
    expect { described_class.new(build(:workspace), deep: true) }.to raise_error(ArgumentError, /development-only/)
  end
end
