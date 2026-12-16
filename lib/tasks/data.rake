namespace :data do
  desc "Show data/ files that differ from what's been imported (new / modified / deleted)"
  task status: :environment do
    changes = Static::DataImporter.changes

    if changes.empty?
      puts "All data files are in sync, nothing to import."
    else
      changes.group_by { |change| change[:status] }.each do |status, files|
        puts "#{status} (#{files.size}):"
        files.each { |change| puts "  #{change[:path]}" }
        puts
      end

      puts "Total: #{changes.size} #{"file".pluralize(changes.size)} out of sync."
    end
  end

  desc "Write every change to the data/ records since the last build, with its commit, to tmp/data_changes.jsonl"
  task changes: :environment do
    changes = Yerba::Record::Changes.build!(ref: ENV.fetch("REF", "HEAD"))

    puts "#{changes.count} changes up to #{changes.head[0, 9]} in #{Yerba::Record::Changes.path}"
  end

  namespace :changes do
    desc "Copy new commits from gzipped changes on stdin into data_commits and data_changes"
    task import: :environment do
      puts "Imported #{DataCommit::Import.new($stdin.binmode).run} commits"
    end
  end

  desc "List events, series and talks in the database that no data/ file produces or claims"
  task orphans: :environment do
    orphans = Static::DataImporter.orphans

    orphans.each do |kind, ids|
      puts "#{kind} (#{ids.size}):"
      ids.each { |id| puts "  #{id}" }
      puts
    end
  end

  desc "Watch data/ for changes and incrementally import them in-process (uses Cruise)"
  task watch: :environment do
    require "cruise"

    data_root = Rails.root.join("data")

    trap("TERM") { exit(0) }

    puts "Watching #{data_root} for changes (Ctrl-C to stop)..."

    watcher = Cruise::Watcher.new(data_root.to_s, only: %w[created modified renamed removed])
    paths = []

    begin
      loop do
        if watcher.io.wait_readable(paths.empty? ? nil : 0.2)
          break if watcher.io.read_nonblock(4096, exception: false).nil?

          while (message = watcher.poll_error)
            warn message
          end

          while (event = watcher.poll)
            paths << event.path if File.extname(event.path).in?(["", ".yml"])
          end
        else
          begin
            result = Static::DataImporter.sync(paths)
            FileUtils.touch(Rails.root.join("tmp/vite-reload")) if Static::DataImporter.changed?(result)
          rescue => e
            warn "error syncing data: #{e.class}: #{e.message}"
          end

          paths = []
        end
      end
    rescue Interrupt
      puts "\nStopped watching."
    ensure
      watcher.close
    end
  end
end
