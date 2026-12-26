# frozen_string_literal: true

require "fileutils"
require "gum"
require "net/http"
require "open3"

namespace :screenshots do
  desc "Capture screenshots of pages affected by data/ changes since the git baseline (set SKIP_SEED=1 to skip seeding)"
  task changed: :environment do
    Screenshots::Capture.new.run
  end
end

module Screenshots
  # One page to screenshot, plus everything needed to name the file and
  # describe it in the pull request body.
  Target = Struct.new(:series, :event, :path, :slug, :alt, keyword_init: true) do
    # image file name
    def file_name
      "#{slug}.png"
    end
  end

  # Maps a changed data file to the page it renders on. Slugs are the folder
  # names, which the `matches_path` validation on Static::Event keeps in sync with the `id`
  # in event.yml and series.yml, so no record lookup is needed.
  #
  # event.yml and schedule.yml can map to more than one page. Every schedule day
  # has its own view, and Events::SchedulesController#show matches params[:date]
  # against the YAML value verbatim (a mismatch raises), so the dates are used as-is.
  # The tickets page is added separately when tickets_url changes.
  EVENT_ROUTES = {
    "cfp.yml" => ["/events/%{event}/cfp", "CFP"],
    "event.yml" => ["/events/%{event}", "event page"],
    "involvements.yml" => ["/events/%{event}/involvements", "involvements"],
    "sponsors.yml" => ["/events/%{event}/sponsors", "sponsors"],
    "venue.yml" => ["/events/%{event}/venue", "venue"],
    "videos.yml" => ["/events/%{event}/talks", "talks"]
  }.freeze

  TICKETS_ROUTE = "/events/%{event}/tickets"

  VIEWPORT_SIZE = "1440,900"

  class Capture
    DEFAULT_BASE_URL = "http://localhost:#{ENV.fetch("PORT", 3000)}"

    attr_reader :base_url, :output_dir

    # Configures the base URL, output directory, and seeding behavior for this capture run.
    # It also mixes the git baseline helpers into the instance because rake files load before the application autoloader is available.
    def initialize(base_url: ENV.fetch("BASE_URL", DEFAULT_BASE_URL), output_dir: Rails.root.join("tmp"), seed: ENV["SKIP_SEED"].blank?)
      @base_url = base_url.to_s.chomp("/")
      @output_dir = Pathname(output_dir)
      @seed = seed

      # GitBaseline keeps changed_paths and baseline_ref in the ClassMethods
      # module ActiveSupport::Concern builds, which only lands on classes that
      # include the concern. Rake files are loaded before the app autoloader is
      # set up, so the mixin has to wait until run time.
      singleton_class.include GitBaseline::ClassMethods
    end

    # Determines which pages changed and captures a screenshot of each one.
    # It prints the plan, seeds the affected series, verifies the dev server, and emits a Markdown snippet for the pull request.
    def run
      targets = targets_for_changed_files

      if targets.empty?
        puts Gum.style("No data files changed that map to a screenshot.", foreground: "8")
        return
      end

      print_plan(targets)
      seed_series(targets)
      ensure_dev_server!

      FileUtils.mkdir_p(output_dir)
      targets.each { |target| capture(target) }
      print_markdown(targets)
    end

    private

    attr_reader :seed

    # --- Mapping ------------------------------------------------------------

    # Converts every changed data path into one or more screenshot targets.
    # It removes duplicates by URL and sorts the remaining targets by series, event, and path.
    def targets_for_changed_files
      targets = Array(changed_paths).flat_map { |path| targets_for_path(path) }
      targets.uniq(&:path).sort_by { |target| [target.series, target.event.to_s, target.path] }
    end

    # Maps a single changed data path to the pages that render it.
    # Series-level files and event-level files are dispatched to their respective builders.
    def targets_for_path(relative_path)
      series, event, file = split_data_path(relative_path)
      return [] if series.nil?

      event ? targets_for_event(series, event, file) : targets_for_series(series, file)
    end

    # Parses a data path into its series, event, and filename components.
    # Paths outside the expected data layout return an empty result.
    def split_data_path(relative_path)
      parts = relative_path.to_s.split("/")
      return [] unless parts.first == "data"

      case parts.size
      when 3 then [parts[1], nil, parts[2]]
      when 4 then [parts[1], parts[2], parts[3]]
      else []
      end
    end

    # Returns the series page target when the changed file is series.yml.
    # No target is produced for other series-level files or for files that do not exist.
    def targets_for_series(series, file)
      return [] unless file == "series.yml"
      return [] unless data_file_exists?(series, nil, file)

      [build_target(series: series, path: "/events/series/#{series}", alt: "#{series} series page")]
    end

    # Builds the screenshot targets for a changed event-level file.
    # It handles the standard file mappings, adds the tickets page when tickets_url changed, and expands schedules into one target per day.
    def targets_for_event(series, event, file)
      if (route = EVENT_ROUTES[file])
        return [] unless data_file_exists?(series, event, file)

        targets = [build_target(series: series, event: event, path: format(route.first, event: event), alt: "#{event} #{route.last}")]

        if file == "event.yml" && tickets_url_changed?(series, event, file)
          targets << build_target(
            series: series,
            event: event,
            path: format(TICKETS_ROUTE, event: event),
            alt: "#{event} tickets page"
          )
        end

        return targets
      end

      return [] unless file == "schedule.yml"

      schedule_targets(series, event)
    end

    # Determines whether the event's tickets_url differs from the value in the git baseline.
    # A missing baseline is treated as an empty value, so a new event with a tickets link counts as a change.
    def tickets_url_changed?(series, event, file)
      path = data_path(series, event, file).to_s
      relative_path = path.sub("#{Rails.root}/", "")

      baseline_value = baseline_file(relative_path)&.value_at("tickets_url")
      current_value = Yerba.parse_file(path).value_at("tickets_url")

      baseline_value != current_value
    rescue => e
      puts Gum.style("Could not compare tickets_url for #{event}: #{e.message}", foreground: "1")
      false
    end

    # Creates one target for each day listed in the event's schedule.
    # Each date is converted to the per-day schedule URL used by the controller.
    def schedule_targets(series, event)
      return [] unless data_file_exists?(series, event, "schedule.yml")

      schedule_dates(series, event).map do |date|
        build_target(
          series: series,
          event: event,
          path: "/events/#{event}/schedule/day/#{date}",
          alt: "#{event} schedule for #{date}"
        )
      end
    end

    # Reads the schedule file and returns the dates of all configured days.
    # Parse failures are reported and return an empty list so the rest of the capture can continue.
    def schedule_dates(series, event)
      document = Yerba.parse_file(data_path(series, event, "schedule.yml").to_s)
      Array(document.value_at("days")).filter_map { |day| day["date"].presence }
    rescue => e
      puts Gum.style("Could not read schedule days for #{event}: #{e.message}", foreground: "1")
      []
    end

    # A file that was deleted (or never existed) has no page worth capturing.
    def data_file_exists?(series, event, file)
      data_path(series, event, file).exist?
    end

    # Builds the absolute path to a file inside the data directory.
    # The event component is omitted for series-level files.
    def data_path(series, event, file)
      data_dir.join(series, *[event].compact, file)
    end

    def data_dir
      @data_dir ||= Rails.root.join("data")
    end

    # Constructs a screenshot target from the supplied page metadata.
    # The filename slug is derived automatically from the page path.
    def build_target(series:, path:, alt:, event: nil)
      Target.new(series: series, event: event, path: path, slug: slug_for(path), alt: alt)
    end

    # Converts a page path into a stable filename slug.
    # events/balkanruby-2025/sponsors => balkanruby-2025-sponsors
    def slug_for(path)
      path.to_s.split("/").reject { |part| part.empty? || part == "events" }.join("-").parameterize
    end

    # --- Seeding ------------------------------------------------------------

    # Imports the series associated with the capture targets into the database.
    # Seeding is skipped when SKIP_SEED is set or when no series are targeted.
    def seed_series(targets)
      series_slugs = targets.map(&:series).uniq
      return if series_slugs.empty? || !seed

      puts Gum.style("Seeding #{series_slugs.join(", ")}", foreground: "6")

      series_slugs.each do |series|
        record = Static::EventSeries.find_by_slug(series)

        if record
          record.import!
        else
          puts Gum.style("Event series '#{series}' not found, skipping seed.", foreground: "1")
        end
      end
    end

    # --- Dev server ---------------------------------------------------------

    # Verifies that the local development server responds successfully before screenshots are taken.
    # It raises an error with setup instructions when the server is unavailable or returns a failure status.
    def ensure_dev_server!
      response = Net::HTTP.get_response(URI.join("#{base_url}/up"))
      return if response.is_a?(Net::HTTPSuccess)

      raise "Dev server at #{base_url} responded #{response.code}."
    rescue SystemCallError, SocketError, Net::OpenTimeout, Net::ReadTimeout => e
      raise "Could not reach the dev server at #{base_url} (#{e.message}). Start it with `bin/dev`, or set BASE_URL."
    end

    # --- Capture ------------------------------------------------------------

    # Captures a full-page screenshot of a single target URL.
    # Successes and failures are printed, and failed targets are recorded for the final report.
    def capture(target)
      url = "#{base_url}#{target.path}"
      destination = output_dir.join(target.file_name)

      print "  #{target.path} ... "

      output, success = run_playwright(url, destination)

      if success
        puts Gum.style("ok", foreground: "2")
      else
        puts Gum.style("failed", foreground: "1")
        puts output.lines.map { |line| "    #{line}" }.join
        failures << target
      end
    rescue => e
      puts Gum.style("failed", foreground: "1")
      puts "    #{e.message}"
      failures << target
    end

    # Invokes Playwright to save a full-page screenshot at the target destination.
    # It returns the command output together with a boolean indicating whether the capture succeeded.
    def run_playwright(url, destination)
      output, _stderr, status = Open3.capture3(
        "npx", "--no-install", "playwright", "screenshot",
        "--full-page",
        "--viewport-size", VIEWPORT_SIZE,
        url,
        destination.to_s
      )

      [output, status.success?]
    rescue Errno::ENOENT
      ["npx was not found on PATH.", false]
    end

    # Returns the list of targets whose screenshots could not be captured.
    # The list is initialized lazily on first access.
    def failures
      @failures ||= []
    end

    # --- Reporting ----------------------------------------------------------

    # Prints the baseline, seeding status, and the list of pages that will be captured.
    # This gives the operator context before the screenshot commands run.
    def print_plan(targets)
      puts
      puts Gum.style("Baseline: #{baseline_ref.presence || "(none found)"}", foreground: "8")
      puts Gum.style("Seeding: #{seed ? "yes" : "skipped (SKIP_SEED)"}", foreground: "8")
      puts Gum.style("#{targets.size} page(s) to capture:", foreground: "4")
      targets.each { |target| puts "  #{target.path}" }
      puts
    end

    # Emits a Markdown Screenshots section listing every successfully captured image.
    # Any failed targets are reported separately after the image list.
    def print_markdown(targets)
      captured = targets - failures

      puts
      puts "## Screenshots"
      puts
      captured.each { |target| puts "![#{target.alt}](./tmp/#{target.file_name})" }

      return if failures.empty?

      puts
      puts Gum.style("#{failures.size} page(s) were not captured:", foreground: "1")
      failures.each { |target| puts "  #{target.path}" }
    end
  end
end
