# frozen_string_literal: true

require "json"

module Yerba
  module Record
    # Every change to the records of all models with an identity, with the commit it came from:
    #
    #   Yerba::Record::Changes.build!     # walks the git history and writes the file at Changes.path
    #   Yerba::Record::Changes.current    # reads that file, nil when there is none
    #
    # Building needs git, reading doesn't. The file has a header line and one line per commit.
    #
    class Changes
      VERSION = 2

      mattr_accessor :path

      def self.current
        return unless path && File.exist?(path)

        mtime = File.mtime(path)
        return @current if @current && @current_source == [path.to_s, mtime]

        @current_source = [path.to_s, mtime]
        @current = read(path)
      end

      def self.reset!
        @current = @current_source = nil
      end

      def self.build!(ref: "HEAD", path: self.path, root: Base.root, models: self.models)
        repository = Repository.new(root)
        head = repository.resolve(ref)
        existing = read(path) if File.exist?(path)
        existing = nil unless existing && existing.models == models.map(&:name).sort && repository.mainline?(existing.head, head)

        return existing if existing&.head == head

        changes = Walker.new(repository, models: models).changes(from: existing&.head, to: head)
        built = new(changes: existing.to_a + changes, head: head, models: models.map(&:name).sort)
        built.write(path)
        reset!

        built
      end

      def self.models
        Record.load_models!

        Base.descendants.select { |model| model.name && model.identity }.sort_by(&:name)
      end

      def self.read(path)
        header, *lines = File.foreach(path, encoding: "UTF-8").map { |line| JSON.parse(line) }
        return unless header && header["version"] == VERSION

        changes = lines.flat_map do |line|
          commit = Commit.new(sha: line["sha"], author: line["author"], email: nil, date: Time.zone.parse(line["date"]), subject: line["subject"])

          line["changes"].map do |record_type, key, action, field, from, to|
            Change.new(record_type: record_type, key: key, action: action, field: field, from: from, to: to, commit: commit)
          end
        end

        new(changes: changes, head: header["head"], models: header["models"])
      end

      include Enumerable

      attr_reader :head, :models

      def initialize(changes:, head:, models:)
        @changes = changes
        @head = head
        @models = models
      end

      def each(&) = @changes.each(&)

      def history_of(model, key)
        histories[[model.name, key]] || []
      end

      def for_model(model)
        (@by_model ||= group_by(&:record_type))[model.name] || []
      end

      def last_date
        @last_date ||= map(&:date).max
      end

      def write(path)
        FileUtils.mkdir_p(File.dirname(path))
        temporary = "#{path}.#{Process.pid}.tmp"

        File.open(temporary, "w:UTF-8") do |file|
          file.puts JSON.generate(version: VERSION, head: head, models: models)

          chunk_while { |before, after| before.commit.sha == after.commit.sha }.each do |changes|
            commit = changes.first.commit

            file.puts JSON.generate(
              sha: commit.sha,
              author: commit.author,
              date: commit.date.utc.iso8601,
              subject: commit.subject,
              changes: changes.map { |change| [change.record_type, change.key, change.action, change.field, change.from, change.to] }
            )
          end
        end

        File.rename(temporary, path)
      end

      private

      def histories
        @histories ||= chunk_while { |before, after| before.commit.sha == after.commit.sha }.each_with_object({}) do |changes, histories|
          renames = changes.select(&:renamed?)
          previous = renames.map { |change| histories.delete([change.record_type, change.from]) }

          renames.zip(previous) do |change, history|
            key = [change.record_type, change.key]
            histories[key] = [*histories[key], *history].sort_by.with_index { |entry, index| [entry.date, index] }
          end

          changes.each { |change| (histories[[change.record_type, change.key]] ||= []) << change }
        end
      end
    end
  end
end
