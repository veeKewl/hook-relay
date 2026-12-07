module CommittedRecords
  def with_database_threads(count, &work)
    ready = Queue.new
    start = Queue.new
    threads = Array.new(count) do |index|
      Thread.new do
        ready << true
        start.pop
        ActiveRecord::Base.connection_pool.with_connection { work.call(index) }
      end
    end
    count.times { ready.pop }
    count.times { start << true }
    threads.map(&:value)
  ensure
    threads&.each(&:join)
  end
end

RSpec.configure do |config|
  config.include CommittedRecords, committed_records: true
end
