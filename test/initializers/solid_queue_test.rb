require "test_helper"

class SolidQueueInitializerTest < ActiveSupport::TestCase
  class AdvancingJob < ActiveJob::Base
    include ActiveJob::Continuable

    cattr_accessor :processed, default: []

    def perform
      step(:advance) do |step|
        3.times do |index|
          processed << index
          step.advance! from: index
        end
      end
    end
  end

  setup do
    AdvancingJob.processed = []
  end

  test "continuable jobs advance through all records in one run" do
    AdvancingJob.stub(:queue_adapter, ActiveJob::QueueAdapters::SolidQueueAdapter.new) do
      assert_no_difference -> { SolidQueue::Job.count } do
        AdvancingJob.perform_now
      end
    end

    assert_equal [0, 1, 2], AdvancingJob.processed
  end

  test "reports whether the worker is stopping" do
    adapter = ActiveJob::QueueAdapters::SolidQueueAdapter.new

    assert_not adapter.stopping?(AdvancingJob.new)

    ActiveJob::QueueAdapters::SolidQueueAdapter.stub(:stopping, true) do
      assert adapter.stopping?(AdvancingJob.new)
    end
  end
end
