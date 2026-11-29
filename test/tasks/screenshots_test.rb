require "test_helper"

class ScreenshotsTaskTest < ActiveSupport::TestCase
  EVENT_PATH = "data/helveticruby/helveticruby-2027/event.yml"
  TICKETS_PATH = "/events/helveticruby-2027/tickets"

  SCHEDULE_EVENT = "blue-ridge-ruby-2026"
  SCHEDULE_PATH = "data/blue-ridge-ruby/#{SCHEDULE_EVENT}/schedule.yml"
  VIDEOS_PATH = "data/blue-ridge-ruby/#{SCHEDULE_EVENT}/videos.yml"
  SCHEDULE_DATES = %w[2026-04-29 2026-04-30 2026-05-01 2026-05-02].freeze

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

  test "captures every schedule day and the talks page when schedule and videos are added together" do
    paths = targets_for_paths([SCHEDULE_PATH, VIDEOS_PATH]).map(&:path)

    expected = SCHEDULE_DATES.map { |date| "/events/#{SCHEDULE_EVENT}/schedule/day/#{date}" }
    expected << "/events/#{SCHEDULE_EVENT}/talks"

    assert_equal expected.sort, paths.sort
  end

  private

  def targets_with_baseline(baseline)
    @capture.stub(:baseline_file, baseline) do
      targets_for_paths([EVENT_PATH])
    end
  end

  def targets_for_paths(paths)
    @capture.stub(:changed_paths, Set.new(paths)) do
      @capture.send(:targets_for_changed_files)
    end
  end
end
