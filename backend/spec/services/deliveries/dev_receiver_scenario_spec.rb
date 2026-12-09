require "rails_helper"

RSpec.describe "Development receiver scenarios" do
  before do
    require Rails.root.join("../dev-webhook-receiver/response_scenario")
  end

  it "advances only verified requests, repeats the last response, and resets its captures" do
    scenario = ResponseScenario.new
    scenario.configure([ { "status" => 429, "retry_after" => "8" }, { "status" => 200, "delay_seconds" => 12 } ])

    expect(scenario.record(headers: {}, verified: false)).to include("status" => 401)
    expect(scenario.record(headers: {}, verified: true)).to include("status" => 429, "retry_after" => "8")
    expect(scenario.record(headers: {}, verified: true)).to include("status" => 200, "delay_seconds" => 12)
    expect(scenario.record(headers: {}, verified: true)).to include("status" => 200)
    expect(scenario.captures.pluck(:response_status)).to eq([ 401, 429, 200, 200 ])

    scenario.reset
    expect(scenario.captures).to be_empty
  end

  it "rejects invalid scenario entries and caps redacted captures" do
    scenario = ResponseScenario.new
    expect {
      scenario.configure([ { "status" => 429, "retry_after" => "8\nnot-a-header" } ]) }.to raise_error(ArgumentError)
    102.times do
      scenario.record(headers: { "x-hookrelay-signature" => "sensitive" }, verified: true)
    end
    expect(scenario.captures.size).to eq(100)
    expect(scenario.captures.to_json).not_to include("sensitive")
  end
end
