require "test_helper"

class Recurring::FetchContributorsJobTest < ActiveJob::TestCase
  test "retries on transient SSL errors instead of failing" do
    client = Object.new
    def client.fetch_all = raise(OpenSSL::SSL::SSLError, "unexpected eof while reading")

    GitHub::ContributorsClient.stub(:new, client) do
      assert_enqueued_with(job: Recurring::FetchContributorsJob) do
        Recurring::FetchContributorsJob.perform_now
      end
    end
  end
end
