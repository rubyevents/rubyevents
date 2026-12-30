# frozen_string_literal: true

module Static
  class DataImporter
    def self.global_models
      [Static::City, Static::Speaker, Static::Topic]
    end

    def self.event_file_imports
      {
        Static::Talk => :import_videos!,
        Static::Sponsor => :import_sponsors!,
        Static::CFP => :import_cfps!,
        Static::Involvement => :import_involvements!
      }
    end

    def self.event_file_associations
      {
        Static::Sponsor => :sponsors,
        Static::CFP => :cfps,
        Static::Involvement => :event_involvements
      }
    end

    def self.series_file_imports
      {
        Static::SeriesCFP => :import_cfps!,
        Static::SeriesSponsor => :import_sponsors!,
        Static::SeriesInvolvement => :import_involvements!
      }
    end

    def self.series_file_associations
      {
        Static::SeriesSponsor => :sponsors,
        Static::SeriesCFP => :cfps,
        Static::SeriesInvolvement => :event_involvements
      }
    end

    def self.series_models
      [Static::EventSeries, *series_file_imports.keys]
    end

    def self.phases
      [
        [Static::City],
        [Static::Speaker],
        [Static::EventSeries],
        [Static::Event],
        [Static::Venue],
        event_file_imports.keys,
        series_file_imports.keys,
        [Static::Topic]
      ]
    end

    def self.import(path, reload: false)
      absolute = Rails.root.join(ImportedFile.relative_path(path)).to_s
      model = model_for(absolute)
      return false unless model

      reload_caches_for(model) if reload

      if model.in?(global_models)
        model.import_all!

        true
      elsif model == Static::EventSeries
        series = series_for(absolute)
        return false unless series

        series.import_series!
        series_tree(series).flat_map { |static_series| static_series.events.to_a }.each(&:import_event!)

        true
      elsif (method = series_file_imports[model])
        series = series_for(absolute)
        return false unless series

        series.public_send(method, series.event_series_record)
        true
      elsif model.in?([Static::Event, Static::Venue])
        event = event_for(absolute)
        return false unless event

        record = event.import_event!
        event.destroy_removed_talks!(record)

        true
      elsif model == Static::Schedule
        true
      else
        with_event(event_for(absolute)) do |static, record|
          static.public_send(event_file_imports.fetch(model), record)
          destroy_talks_not_in_data!(record.talks, reason: "Importing #{ImportedFile.relative_path(absolute)}") if model == Static::Talk
        end
      end
    end

    def self.remove(path, reload: true)
      absolute = Rails.root.join(ImportedFile.relative_path(path)).to_s
      model = model_for(absolute)
      return false unless model

      reload_caches_for(model) if reload

      slug = slug_for(model, absolute)

      if (association = event_file_associations[model])
        return false if moved?(Static::Event.find_by_slug(slug), absolute)

        event = ::Event.find_by(slug: slug)
        return false unless event

        event.public_send(association).destroy_all
        true
      elsif (association = series_file_associations[model])
        return false if moved?(Static::EventSeries.find_by_slug(slug), absolute)

        event_series = ::EventSeries.find_by(slug: slug)
        return false unless event_series

        event_series.public_send(association).destroy_all
        true
      elsif model == Static::Venue
        static = Static::Event.find_by_slug(slug)
        return false unless static

        static.import_event!
        true
      elsif model == Static::Talk
        return false if moved?(Static::Event.find_by_slug(slug), absolute)

        event = ::Event.find_by(slug: slug)
        return false unless event

        destroy_talks_not_in_data!(event.talks, reason: "Removing #{ImportedFile.relative_path(absolute)}")
        true
      elsif model == Static::Event
        remove_event(slug, relative_path: ImportedFile.relative_path(absolute))
      elsif model == Static::EventSeries
        remove_series(slug)
      else
        false
      end
    end

    def self.remove_event(slug, relative_path: "event #{slug}")
      event = ::Event.find_by(slug: slug)
      return false if event.nil? || Static::Event.find_by_slug(slug).present?

      claimant = Static::Event.all.find { |static| static.old_ids.include?(slug) }
      claimant_series = Static::EventSeries.all.find { |series| series.old_event_ids.include?(slug) }
      claimant_record = claimant && ::Event.find_by(slug: claimant.slug)

      if claimant && claimant_record.nil?
        raise ImportError, "Event #{slug} is listed in #{claimant.slug}'s old_ids, but #{claimant.slug} isn't in the database yet, so it can't be merged into it."
      end

      destroy_talks_not_in_data!(event.talks, reason: "Removing #{relative_path}")

      if claimant
        claimant.sync_old_slugs!(claimant_record)
      elsif claimant_series
        claimant_series.merge_old_events!(claimant_series.event_series_record)
      end

      return true unless ::Event.exists?(event.id)

      if claimant || claimant_series
        raise ImportError, "Event #{slug} is listed in #{claimant&.slug || claimant_series.slug}'s old_ids or old_event_ids but couldn't be merged because it still has talks or attendees. Move its talks with old_talk_ids first."
      end

      if event.talks.exists? || event.event_participations.where.not(role: "speaker").exists? || ::EventCheckIn.exists?(event: event)
        raise ImportError, "Event #{slug} was removed from data/ but still has talks, attendees or check-ins. List it in another event's old_ids or its series' old_event_ids to merge it."
      end

      ::Event.where(canonical_id: event.id).update_all(canonical_id: nil)
      event.destroy!
      true
    end

    def self.remove_series(slug)
      event_series = ::EventSeries.includes(:events).find_by(slug: slug)
      return false if event_series.nil? || Static::EventSeries.find_by_slug(slug).present?

      if (claimant = Static::EventSeries.all.find { |series| series.old_ids.include?(slug) })
        target = claimant.event_series_record

        event_series.subscriptions.find_each do |subscription|
          if target.subscriptions.exists?(user_id: subscription.user_id)
            subscription.destroy!
          else
            subscription.update!(subscribable: target)
          end
        end
        event_series.subscriptions.reset
        event_series.aliases.update_all(aliasable_id: target.id)
      end

      if event_series.events.exists? || event_series.subscriptions.exists?
        raise ImportError, "Series #{slug} was removed from data/ but still has events or followers. Move its events to another series' folder, or list it in that series' old_ids to merge it."
      end

      event_series.destroy!
      true
    end

    def self.destroy_talks_not_in_data!(talks, reason:)
      in_data = talk_ids_in_data
      orphans = talks.where(static_id: talks.pluck(:static_id).reject { |id| in_data.include?(id) })
      return if orphans.none?

      # Destroying a parent cascades to its child talks, wherever they are stored: collect the descendants that go
      # with it, and the ones still in the data, which get detached instead.
      doomed = orphans.pluck(:id)
      kept_children = []
      frontier = doomed

      while frontier.any?
        kept, lost = ::Talk.where(parent_talk_id: frontier).pluck(:id, :static_id).partition { |_id, static_id| in_data.include?(static_id) }
        kept_children.concat(kept.map(&:first))
        frontier = lost.map(&:first) - doomed
        doomed += frontier
      end

      doomed_talks = ::Talk.where(id: doomed)
      watched = doomed_talks.where(id: ::WatchedTalk.select(:talk_id)).or(doomed_talks.where(id: ::WatchListTalk.select(:talk_id))).pluck(:static_id)
      watched -= removed_talk_ids_in_data.to_a

      if watched.any?
        raise ImportError, "#{reason} would delete #{watched.size} watched or saved #{"talk".pluralize(watched.size)} that no data file lists anymore (#{watched.first(5).join(", ")}). List them in an event's old_talk_ids to keep that history, or in removed_talk_ids to delete them."
      end

      ::Talk.where(id: kept_children).update_all(parent_talk_id: nil) if kept_children.any?

      orphans.destroy_all
    end

    def self.talk_ids_in_data
      @talk_ids_in_data ||= (Static::Talk.ids + Static::Event.all.flat_map(&:old_talk_ids)).to_set
    end

    def self.removed_talk_ids_in_data
      Static::Event.all.flat_map { |event| Array(event["removed_talk_ids"]) }.to_set + Static::EventSeries.all.flat_map(&:removed_talk_ids)
    end

    def self.orphans
      event_slugs = Static::Event.all.map(&:slug).to_set + Static::Event.all.flat_map(&:old_ids) + Static::EventSeries.all.flat_map(&:old_event_ids)
      series_slugs = Static::EventSeries.all.map(&:slug).to_set + Static::EventSeries.all.flat_map(&:old_ids)
      talk_ids = talk_ids_in_data

      {
        events: ::Event.pluck(:slug).reject { |slug| event_slugs.include?(slug) },
        series: ::EventSeries.pluck(:slug).reject { |slug| series_slugs.include?(slug) },
        talks: ::Talk.pluck(:static_id).reject { |id| talk_ids.include?(id) }
      }
    end

    def self.moved?(static, absolute)
      static.present? && File.exist?(File.join(File.dirname(static.file_path), File.basename(absolute)))
    end

    def self.slug_for(model, absolute)
      return nil unless model.file_glob

      params = model.path_params_for(absolute) || {}
      params[:event_id] || params[:event_series_id] || params[:id]
    end

    def self.series_tree(series)
      [series, *series.children.flat_map { |child| series_tree(child) }]
    end

    def self.sync(paths, logger: nil)
      log = logger || method(:puts)
      relatives = paths.map { |path| ImportedFile.relative_path(path) }.uniq
      only = relatives if relatives.all? { |relative| relative.end_with?(".yml") }

      unload_all!

      with_indexing_for { seed_changed!(only: only, logger: log) }
    end

    def self.with_indexing_for
      started_at = Time.current
      counts_before = Search::Backend.record_counts

      result = Search::Backend.without_indexing { yield started_at }
      Search::Backend.reindex_changed_since(started_at, counts_before: counts_before) if changed?(result)

      result
    end

    def self.record_speaker_participations(since: nil)
      user_talks = ::UserTalk.kept
      user_talks = user_talks.where(updated_at: since..).or(user_talks.where(talk_id: ::Talk.where(updated_at: since..).select(:id))) if since

      user_talks.includes(:user, talk: :event).find_each do |user_talk|
        event = user_talk.talk&.event
        next unless user_talk.user && event

        ::EventParticipation.record(user: user_talk.user, event: event, role: :speaker)
      end
    end

    def self.changed?(result)
      (result[:imported] + result[:removed]).positive?
    end

    def self.unload_all!
      (phases.flatten + [Static::Schedule]).each(&:unload!)
      @talk_ids_in_data = nil
    end

    def self.with_timings
      queries = 0
      query_time = 0.0
      transaction_time = 0.0

      subscriber = ->(_name, started, finished, _id, payload) do
        if payload[:name] == "TRANSACTION"
          transaction_time += finished - started
        else
          queries += 1
          query_time += finished - started
        end
      end

      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      result = ActiveSupport::Notifications.subscribed(subscriber, "sql.active_record", monotonic: true) { yield }
      duration = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at

      [result, format("in %.2fs (%d queries in %.2fs, transactions in %.2fs)", duration, queries, query_time, transaction_time)]
    end

    def self.seed_changed!(only: nil, force: false, logger: nil)
      log = logger || method(:puts)
      seed_started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      only = only&.to_set
      @talk_ids_in_data = nil
      imported = 0
      removed = 0
      skipped = 0
      failed = []
      touched = []

      seed_phases.each do |paths|
        paths.each do |path|
          relative = ImportedFile.relative_path(path)
          next if only && !only.include?(relative)

          unless force || ImportedFile.changed?(relative)
            skipped += 1
            next
          end

          fingerprint = ImportedFile.digest(relative)

          found, timings = with_timings { import(relative) }

          if found
            ImportedFile.record!(relative, fingerprint: fingerprint)
            imported += 1
            touched << relative
            log.call("imported #{relative} #{timings}")
          else
            failed << relative
            log.call("error importing #{relative}: no matching event or series in data/")
          end
        rescue => e
          failed << relative
          log.call("error importing #{relative}: #{e.class}: #{e.message}")
        end
      end

      missing = removal_order(ImportedFile.missing_paths)
      missing = missing.select { |relative| only.include?(relative) } if only
      record_files, child_files = missing.partition { |relative| model_for(Rails.root.join(relative).to_s).in?([Static::Event, Static::EventSeries]) }

      removed += remove_paths(child_files, touched: touched, failed: failed, logger: log)
      failed.concat(finalize!(touched, logger: log))

      # Events and series go last, so the talk migrations and merges in finalize! have emptied the ones being merged away.
      removed_records = []
      removed += remove_paths(record_files, touched: removed_records, failed: failed, logger: log)
      failed.concat(finalize!(removed_records, logger: log)) if removed_records.any?

      log.call("Incremental seed complete: #{imported} imported, #{removed} removed, #{skipped} unchanged, #{failed.size} failed, in #{(Process.clock_gettime(Process::CLOCK_MONOTONIC) - seed_started_at).round(1)}s")

      {imported: imported, removed: removed, skipped: skipped, failed: failed}
    end

    def self.remove_paths(relatives, touched:, failed:, logger:)
      relatives.count do |relative|
        removed = remove(relative, reload: false)

        ImportedFile.forget!(relative)
        touched << relative
        logger.call("removed #{relative}")

        removed
      rescue => e
        failed << relative
        logger.call("error removing #{relative}: #{e.class}: #{e.message}")

        false
      end
    end

    def self.removal_order(relatives)
      ordered = phases

      relatives.sort_by do |relative|
        model = model_for(Rails.root.join(relative).to_s)

        -(ordered.index { |models| models.include?(model) } || -1)
      end
    end

    def self.changes
      signature = state_signature
      cached = @changes_cache
      return cached[:changes] if cached && cached[:signature] == signature

      result = compute_changes
      @changes_cache = {signature: signature, changes: result}
      result
    end

    def self.data_files
      seed_phases.flatten.map { |path| ImportedFile.relative_path(path) }.uniq
    end

    def self.compute_changes
      stored = ImportedFile.pluck(:file_path, :fingerprint).to_h
      on_disk = data_files

      pending = on_disk.filter_map do |relative|
        digest = ImportedFile.digest(relative)
        next if stored[relative] == digest

        {path: relative, status: stored.key?(relative) ? "modified" : "new"}
      end

      deleted = (stored.keys - on_disk).map { |relative| {path: relative, status: "deleted"} }

      (pending + deleted).sort_by { |change| change[:path] }
    end

    def self.state_signature
      imported = [ImportedFile.count, ImportedFile.maximum(:updated_at)&.to_i]
      return imported unless Rails.env.development?

      paths = seed_phases.flatten
      latest_mtime = paths.filter_map { |path| File.mtime(path).to_f if File.exist?(path) }.max

      [paths.size, latest_mtime, *imported]
    end

    def self.finalize!(relatives, logger:)
      absolutes = relatives.map { |relative| Rails.root.join(relative).to_s }
      models = absolutes.index_with { |absolute| model_for(absolute) }

      events = models.filter_map { |absolute, model| event_for(absolute) if model && !model.in?(global_models) && !model.in?(series_models) }.uniq
      series = (
        models.filter_map { |absolute, model| series_for(absolute) if model&.in?(series_models) } +
        models.filter_map { |absolute, model| series_for(File.dirname(absolute)) if model == Static::Event } +
        events.filter_map(&:series)
      ).uniq

      failed = []

      migrating = events.select { |event| event.old_talk_ids.any? }
      records = ::Event.where(slug: migrating.map(&:slug)).index_by(&:slug)

      migrating.each do |event|
        record = records[event.slug]
        event.migrate_old_talks!(record) if record
      rescue => e
        failed << forget_after_failure(event.file_path, e, logger)
      end

      series.each do |static_series|
        record = static_series.event_series_record

        static_series.merge_old_events!(record)
        static_series.update_frequency!(record)
      rescue => e
        failed << forget_after_failure(static_series.file_path, e, logger)
      end

      failed
    end

    def self.forget_after_failure(file_path, error, logger)
      relative = ImportedFile.relative_path(file_path)

      ImportedFile.forget!(relative)
      logger.call("error finishing #{relative}: #{error.class}: #{error.message}")

      relative
    end

    def self.event_for(absolute_path)
      Static::Event.find_by_file_path(File.join(File.dirname(absolute_path), "event.yml"))
    end

    def self.series_for(absolute_path)
      Static::EventSeries.find_by_file_path(File.join(File.dirname(absolute_path), "series.yml"))
    end

    def self.with_event(static)
      return false unless static

      record = ::Event.find_by(slug: static.slug) || static.import_event!
      return false unless record

      yield(static, record)

      true
    end

    def self.seed_phases
      phases.map { |models| models.flat_map { |model| files_for(model) } }
    end

    def self.files_for(model)
      return [model.file_path] unless model.file_glob

      Dir[model.file_glob].sort.select { |file| model.sibling_file?(file) }
    end

    def self.model_for(absolute_path)
      (phases.flatten + [Static::Schedule]).find do |model|
        if model.file_glob
          model.path_params_for(absolute_path) && model.sibling_file?(absolute_path)
        else
          model.file_path == absolute_path
        end
      end
    end

    def self.reload_caches_for(model)
      model.unload!
      @talk_ids_in_data = nil

      return if model.in?(global_models)

      Static::Event.unload!
      Static::EventSeries.unload!
    end
  end
end
