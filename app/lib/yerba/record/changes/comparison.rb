# frozen_string_literal: true

module Yerba
  module Record
    class Changes
      # Pairs the records of one model before and after a commit and lists what changed.
      class Comparison
        def initialize(model, before, after)
          @model = model
          @before = before
          @after = after
          @pairs = []
        end

        def changes(commit)
          pair_by_key
          pair_by_previous_key
          pair_within_files { |entry| [entry.name] }
          @model.identity.or_by.each { |field| pair_within_files { |entry| entry.alternatives[field] } }

          [
            *@before.map { |entry| change(commit, entry, "removed", from: values(entry)) },
            *@after.map { |entry| change(commit, entry, "added", to: values(entry)) },
            *@pairs.flat_map { |before, after| changes_between(before, after, commit) }
          ]
        end

        private

        def pair_by_key
          candidates = @before.group_by(&:key)

          pair { |entry| candidates[entry.key]&.shift }
        end

        def pair_by_previous_key
          candidates = @before.index_by(&:key)

          pair { |entry| entry.previous_keys.filter_map { |key| candidates.delete(key) }.first }
        end

        def pair_within_files
          before = @before.group_by { |entry| [entry.file, yield(entry)] }
          after = @after.group_by { |entry| [entry.file, yield(entry)] }

          pair do |entry|
            key = [entry.file, yield(entry)]

            before[key].first if key.last && before[key]&.one? && after[key].one?
          end
        end

        def pair
          pairs = @after.filter_map { |entry| (match = yield(entry)) && [match, entry] }
          return if pairs.empty?

          matched = Set.new.compare_by_identity.merge(pairs.flatten(1))

          @pairs.concat(pairs)
          @before = @before.reject { |entry| matched.include?(entry) }
          @after = @after.reject { |entry| matched.include?(entry) }
        end

        def changes_between(before, after, commit)
          changes = []
          owner = @model.identity.owner

          changes << change(commit, after, "renamed", from: before.key, to: after.key) if before.key != after.key
          changes << change(commit, after, "updated", field: owner.to_s, from: before.owner, to: after.owner) if before.owner != after.owner

          (before.fields.keys | after.fields.keys).each do |field|
            from = before.fields[field]
            to = after.fields[field]
            next if from == to

            from = to = nil if after.references.include?(field)
            changes << change(commit, after, "updated", field: field, from: from, to: to)
          end

          changes
        end

        def change(commit, entry, action, **details)
          Change.new(record_type: @model.name, key: entry.key, action: action, commit: commit, **details)
        end

        def values(entry)
          owner = @model.identity.owner
          values = entry.fields.except(*entry.references)

          owner ? values.merge(owner.to_s => entry.owner) : values
        end
      end
    end
  end
end
