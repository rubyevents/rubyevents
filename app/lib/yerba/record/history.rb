# frozen_string_literal: true

module Yerba
  module Record
    # Git history of a record, read from `Changes`:
    #
    #   talk.history                        # every change to the record, oldest first
    #   talk.history(:video_provider)       # the changes to that field
    #   talk.commit                         # the last commit that changed the record
    #   talk.created_at                     # when the record was added
    #   talk.commit_for(:video_provider)    # the last commit that changed that field
    #   Static::Talk.history                # every change to the model's records, including removed ones
    #   Static::Talk.where(created_at: Date.new(2026, 9, 1)..)
    #
    # `git blame` of the lines the record spans covers what `Changes` doesn't have: commits made after it was built,
    # models without an identity, and everything when no changes file was built.
    #
    # Records parsed from a string have no history, and lines that aren't committed yet are skipped.
    #
    module History
      extend ActiveSupport::Concern

      class_methods do
        def history
          Changes.current&.for_model(self) || []
        end
      end

      def history(field = nil)
        current = Changes.current
        key = identity_key if current && in_tracked_file?
        changes = key ? current.history_of(self.class, key) : []

        field ? changes.select { |change| change.field == field.to_s } : changes
      end

      def commits
        recorded = history.map(&:commit).uniq

        recorded + blamed_commits(source_location, recorded: recorded.any?)
      end

      def commit
        commits.last
      end

      def first_commit
        commits.first
      end

      def created_at
        first_commit&.date
      end

      def updated_at
        commit&.date
      end

      def commit_for(key)
        recorded = history
        blamed = blamed_commits(source_location(key), recorded: recorded.any?).last

        blamed || history(key).last&.commit || (recorded.first&.commit if key?(key))
      end

      private

      def in_tracked_file?
        record = root_record
        path = record.document&.path

        path.present? && File.expand_path(path) == record.class.path_for(record.path_params, root: record.path_root)
      end

      def blamed_commits(location, recorded:)
        path = document&.path
        return [] unless location && path && File.exist?(path)
        return [] if recorded && File.mtime(path) <= File.mtime(Changes.path)

        commits = Blame.for(path).commits_in(location.start_line..location.end_line).sort_by(&:date)

        recorded ? commits.select { |commit| commit.date > Changes.current.last_date } : commits
      end
    end
  end
end
