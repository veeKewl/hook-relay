require "rails_helper"

RSpec.describe Deliveries::MonitoringFixture do
  it "rejects fixture generation outside development and production rehearsal" do
    expect { described_class.new(build(:workspace), deep: true) }
      .to raise_error(ArgumentError, /disposable history rehearsal/)
  end

  context "in production" do
    before do
      allow(Rails).to receive(:env).and_return(ActiveSupport::EnvironmentInquirer.new("production"))
      allow(ENV).to receive(:[]).and_call_original
    end

    it "rejects a named rehearsal workspace unless rehearsal mode is enabled" do
      allow(ENV).to receive(:[]).with("HOOKRELAY_REHEARSAL").and_return("0")
      workspace = build(:workspace, name: "Phase 7 history rehearsal fixture")

      expect { described_class.new(workspace, deep: true) }
        .to raise_error(ArgumentError, /disposable history rehearsal/)
    end

    it "permits only a dedicated history workspace in rehearsal mode" do
      allow(ENV).to receive(:[]).with("HOOKRELAY_REHEARSAL").and_return("1")
      workspace = build(:workspace, name: "Phase 7 history rehearsal fixture")

      expect { described_class.new(workspace, deep: true) }.not_to raise_error
      expect { described_class.new(build(:workspace), deep: true) }
        .to raise_error(ArgumentError, /disposable history rehearsal/)
    end
  end
end
