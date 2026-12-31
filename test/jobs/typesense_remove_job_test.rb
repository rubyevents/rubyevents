# frozen_string_literal: true

require "test_helper"

class TypesenseRemoveJobTest < ActiveJob::TestCase
  setup do
    @requests = []
    @status = 200

    stub_request(:any, %r{/collections/}).to_return do |request|
      @requests << [request.method, "#{request.uri.path}#{"?#{request.uri.query_values["filter_by"]}" if request.uri.query}"]
      {status: @status, body: {name: "User_1", message: "Not Found"}.to_json, headers: {"Content-Type" => "application/json"}}
    end
  end

  test "removes the document of a record that was destroyed before the job runs" do
    user = User.create!(name: "Deleted Speaker")
    clear_enqueued_jobs

    user.destroy!

    assert_enqueued_with(job: TypesenseRemoveJob, args: [User, user.id.to_s])
    perform_jobs
    assert_equal [[:delete, "/collections/User/documents/#{user.id}"]], @requests
  end

  test "removes the transcript passages of a destroyed talk" do
    perform(Talk, "999999999")

    assert_equal [
      [:delete, "/collections/transcript_passages/documents?talk_id:=[999999999]"],
      [:delete, "/collections/Talk/documents/999999999"]
    ], @requests
  end

  test "every searchable model enqueues the document id the gem uses" do
    Search::Backend.indexed_models.each do |model|
      record = model.new(id: 999_999_999)

      assert_enqueued_with(job: TypesenseRemoveJob, args: [model, "999999999"]) do
        record.typesense_enqueue_remove_from_index!
      end
    end
  end

  test "succeeds when the document or its collection is already gone" do
    @status = 404

    assert_nothing_raised { perform(Talk, "999999999") }
    assert_equal 2, @requests.size
  end

  test "raises when the document could not be removed" do
    @status = 401

    assert_raises(::Typesense::Error::RequestUnauthorized) { perform(User, "999999999") }
  end

  test "indexes a record that exists again instead of removing it" do
    user = users(:one)
    indexed = []

    User.stub(:typesense_index!, ->(record) { indexed << record }) { perform(User, user.id.to_s) }

    assert_equal [user], indexed
    assert_empty @requests
  end

  test "is not enqueued when the destroy is rolled back" do
    user = User.create!(name: "Kept Speaker")

    assert_no_enqueued_jobs(only: TypesenseRemoveJob) do
      User.transaction do
        user.destroy!
        raise ActiveRecord::Rollback
      end
    end
  end

  test "is enqueued once the surrounding transaction commits" do
    user = User.create!(name: "Deleted Speaker")

    assert_enqueued_jobs(1, only: TypesenseRemoveJob) do
      User.transaction do
        user.destroy!
        assert_no_enqueued_jobs(only: TypesenseRemoveJob)
      end
    end
  end

  test "does nothing when Typesense is unavailable" do
    TypesenseRemoveJob.perform_now(User, "999999999")

    assert_empty @requests
  end

  private

  def perform(model, document_id)
    TypesenseRemoveJob.perform_later(model, document_id)
    perform_jobs
  end

  def perform_jobs
    Search::Backend::Typesense.stub(:available?, true) { perform_enqueued_jobs }
  end
end
