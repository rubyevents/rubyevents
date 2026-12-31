# frozen_string_literal: true

require "test_helper"

class TypesenseIndexJobTest < ActiveJob::TestCase
  test "indexes the record" do
    user = users(:one)
    indexed = []

    User.stub(:typesense_index!, ->(record) { indexed << record }) { perform(user, "typesense_index!") }

    assert_equal [user], indexed
  end

  test "discards jobs of a record that was deleted in the meantime" do
    %w[typesense_index! typesense_remove_from_index!].each do |method|
      user = User.create!(name: "Deleted Speaker")
      clear_enqueued_jobs
      TypesenseIndexJob.perform_later(user, method)
      user.delete

      assert_nothing_raised { perform_jobs }
      assert_no_enqueued_jobs
    end
  end

  test "still performs removals enqueued before TypesenseRemoveJob existed" do
    user = users(:one)
    removed = []

    User.stub(:typesense_remove_from_index!, ->(record) { removed << record }) { perform(user, "typesense_remove_from_index!") }

    assert_equal [user], removed
  end

  private

  def perform(...)
    TypesenseIndexJob.perform_later(...)
    perform_jobs
  end

  def perform_jobs
    Search::Backend::Typesense.stub(:available?, true) { perform_enqueued_jobs }
  end
end
