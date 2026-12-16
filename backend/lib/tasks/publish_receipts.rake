namespace :publish_receipts do
  desc "Populate receipts for unexpired keyed events in bounded batches"
  task backfill: :environment do
    puts "Added #{Events::ReceiptBackfill.run} publish receipts."
  end

  desc "Verify scope, coverage, timestamps, and canonical fingerprint parity for publish receipts"
  task verify: :environment do
    puts "Verified #{Events::ReceiptBackfill.verify!} publish receipts."
  end
end

namespace :publish_receipts do
  desc "Retire the legacy unique guard after a maintainer has verified cutover compatibility"
  task retire_legacy_index: :environment do
    unless ENV["HOOKRELAY_RETIRE_LEGACY_PUBLISH_INDEX"] == "1" && Events::Publisher.receipt_mode == "receipt"
      abort "Retirement requires receipt mode and explicit confirmation that no eligible release depends on the " \
"legacy index."
    end

    Events::ReceiptBackfill.verify!
    require Rails.root.join("db/compatibility_migrate/20261210020004_retire_legacy_publish_key_index")
    RetireLegacyPublishKeyIndex.new.migrate(:up)
  end
end
