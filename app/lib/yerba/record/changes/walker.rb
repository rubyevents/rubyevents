# frozen_string_literal: true

module Yerba
  module Record
    class Changes
      # Compares the records of every changed file before and after each commit.
      class Walker
        CACHED_FILES = 100

        def initialize(repository, models:)
          @repository = repository
          @file_models = models.select(&:path)
          @snapshots = {}
          @substitutes = {}
        end

        def changes(from:, to:)
          @siblings = from ? siblings_in(@repository.files_at(from, paths)) : Set.new
          changes = []

          @repository.each_commit(from: from, to: to, paths: paths) do |commit, files|
            before_siblings = @siblings.dup
            update_siblings(files)

            files += reassigned_files(commit, files, before_siblings) if before_siblings != @siblings

            changes.concat(changes_in(commit, files, before_siblings))
          end

          changes
        ensure
          @repository.close
        end

        private

        def paths
          @paths ||= @file_models.map { |model| model.path.split("/").first }.uniq
        end

        def sibling_names
          @sibling_names ||= @file_models.flat_map { |model| [model.sibling_file, model.skipped_beside] }.compact.uniq
        end

        def siblings_in(files)
          files.select { |path| sibling_names.include?(File.basename(path)) }.to_set
        end

        def update_siblings(files)
          files.each { |file| @siblings.delete(file.before_path) if file.removed? || file.before_path != file.after_path }
          files.each { |file| @siblings.add(file.after_path) if !file.removed? && sibling_names.include?(File.basename(file.after_path)) }
        end

        def reassigned_files(commit, files, before_siblings)
          directories = (before_siblings ^ @siblings).map { |path| File.dirname(path) }.uniq
          changed = files.to_set(&:after_path)

          @repository.files_in(commit.sha, directories).filter_map do |path, sha|
            next if changed.include?(path) || model_for(path, before_siblings) == model_for(path, @siblings)

            Repository::FileChange.new(before_sha: sha, after_sha: sha, status: "M", before_path: path, after_path: path)
          end
        end

        def model_for(path, siblings)
          candidates = (@candidates ||= {})[path] ||= @file_models.select { |model| model.path_pattern.dynamic? ? model.path_pattern.match(path) : model.path == path }

          candidates.find do |model|
            directory = File.dirname(path)

            next false if model.sibling_file && !siblings.include?("#{directory}/#{model.sibling_file}")

            !(model.skipped_beside && siblings.include?("#{directory}/#{model.skipped_beside}"))
          end
        end

        def changes_in(commit, files, before_siblings)
          before = []
          after = []

          files.each_with_index do |file, index|
            before_model = model_for(file.before_path, before_siblings) unless file.added?
            after_model = model_for(file.after_path, @siblings) unless file.removed?

            before_entries = before_model ? snapshot(before_model, file.before_sha, file.before_path) : []
            after_entries = after_model ? snapshot(after_model, file.after_sha, file.after_path, otherwise: before_entries) : []

            before.concat(before_entries.map { |entry| entry.with(file: index) })
            after.concat(after_entries.map { |entry| entry.with(file: index) })
          end

          before = before.group_by(&:model)
          after = after.group_by(&:model)

          (before.keys | after.keys).flat_map do |model|
            Comparison.new(model, before[model] || [], after[model] || []).changes(commit)
          end
        end

        def snapshot(model, sha, path, otherwise: [])
          key = [model, sha, path]
          return @substitutes[key] if @substitutes.key?(key)

          if @snapshots.key?(key)
            @snapshots[key] = @snapshots.delete(key)
          else
            @snapshots.shift if @snapshots.size >= CACHED_FILES
            @snapshots[key] = Snapshot.entries(model, @repository.content(sha), path)
          end
        rescue Yerba::ParseError
          @substitutes[key] = otherwise
        end
      end
    end
  end
end
