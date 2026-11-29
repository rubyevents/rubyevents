require "test_helper"

class ScreenshotsTaskTest < ActiveSupport::TestCase
  EVENT_PATH = "data/helveticruby/helveticruby-2027/event.yml"
  TICKETS_PATH = "/events/helveticruby-2027/tickets"

  setup do
    Rails.application.load_tasks unless defined?(Screenshots::Capture)
    @capture = Screenshots::Capture.new
  end

  test "captures the tickets page when tickets_url changed" do
    baseline = Yerba.parse(%(---\ntickets_url: ""\n))

    paths = targets_with_baseline(baseline).map(&:path)

    assert_includes paths, "/events/helveticruby-2027"
    assert_includes paths, TICKETS_PATH
  end

  test "does not capture the tickets page when tickets_url is unchanged" do
    baseline = Yerba.parse(File.read(Rails.root.join(EVENT_PATH)))

    paths = targets_with_baseline(baseline).map(&:path)

    assert_includes paths, "/events/helveticruby-2027"
    refute_includes paths, TICKETS_PATH
  end

  private

  def targets_with_baseline(baseline)
    @capture.stub(:changed_paths, Set[EVENT_PATH]) do
      @capture.stub(:baseline_file, baseline) do
        @capture.send(:targets_for_changed_files)
      end
    end
  end
end
