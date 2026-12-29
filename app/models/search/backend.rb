# frozen_string_literal: true

module Search::Backend
  REINDEX_BATCH_SIZE = 25

  mattr_accessor :skip_indexing, default: false

  class << self
    attr_writer :default_backend_key

    def without_indexing(&block)
      original = skip_indexing
      self.skip_indexing = true
      yield
    ensure
      self.skip_indexing = original
    end

    def backends
      @backends ||= {
        sqlite_fts: Search::Backend::SQLiteFTS,
        typesense: Search::Backend::Typesense
      }.freeze
    end

    def available_backends
      backends.select { |_key, klass| klass.available? }.keys
    end

    def resolve(preferred = nil)
      if preferred && backends.key?(preferred.to_sym)
        backend = backends[preferred.to_sym]
        return backend if backend.available?
      end

      default_backend
    end

    def default_backend
      resolve(default_backend_key)
    end

    def default_backend_key
      return @default_backend_key if @default_backend_key

      if Search::Backend::Typesense.available?
        :typesense
      else
        :sqlite_fts
      end
    end

    def index(record)
      return if skip_indexing

      backends.each_value { |backend| index_in(backend, record) }
    end

    def index_all(records)
      return if skip_indexing || records.empty?

      backends.each_value do |backend|
        backend.indexer.index_all(records) if backend.available?
      rescue => e
        Rails.logger.error("Failed to index a batch of #{records.size} records in #{backend.name}, indexing them one by one: #{e.message}")

        records.each { |record| index_in(backend, record) }
      end
    end

    def remove(record)
      backends.each_value do |backend|
        backend.indexer.remove(record) if backend.available?
      rescue => e
        Rails.logger.error("Failed to remove #{record.class}##{record.id} from #{backend.name}: #{e.message}")
      end
    end

    def reindex_all
      backends.each_value do |backend|
        backend.indexer.reindex_all if backend.available?
      rescue => e
        Rails.logger.error("Failed to reindex all in #{backend.name}: #{e.message}")
      end
    end

    def indexed_models
      [::Talk, ::User, ::Event, ::Topic, ::EventSeries, ::Organization]
    end

    def record_counts
      indexed_models.to_h { |model| [model, model.count] }
    end

    def reindex_changed_since(time, counts_before: nil)
      all_changed_since(time).each do |scope|
        count = scope.count
        next if count.zero?

        log_duration("indexed #{count} changed #{scope.klass.model_name.plural}") do
          scope.find_in_batches(batch_size: REINDEX_BATCH_SIZE) { |records| index_all(records) }
        end
      end

      shrunk = counts_before ? models_with_deletions_since(time, counts_before) : indexed_models

      backends.each_value do |backend|
        next unless backend.available?

        if shrunk.any? && backend.indexer.respond_to?(:remove_deleted)
          log_duration("removed deleted #{shrunk.map { |model| model.model_name.plural }.to_sentence}") { backend.indexer.remove_deleted(shrunk) }
        end

        if backend.indexer.respond_to?(:refresh_facets)
          log_duration("refreshed languages, locations and kinds") { backend.indexer.refresh_facets }
        end
      rescue => e
        Rails.logger.error("Failed to finish reindexing in #{backend.name}: #{e.message}")
      end
    end

    private

    def index_in(backend, record)
      backend.indexer.index(record) if backend.available?
    rescue => e
      Rails.logger.error("Failed to index #{record.class}##{record.id} in #{backend.name}: #{e.message}")
    end

    def log_duration(message)
      started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      result = yield

      Rails.logger.info(format("Search: %s in %.1fs", message, Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at))

      result
    end

    def models_with_deletions_since(time, counts_before)
      indexed_models.select do |model|
        model.count < counts_before.fetch(model, 0) + model.where(created_at: time..).count
      end
    end

    def all_changed_since(time)
      events = ::Event.where(updated_at: time..)
      topics = ::TalkTopic.where(updated_at: time..)

      [
        changed_since(::Talk, time).or(::Talk.where(event_id: events.select(:id))).or(::Talk.where(id: topics.select(:talk_id))),
        changed_since(::User, time).or(speakers_changed_since(time)),
        changed_since(::Event, time),
        changed_since(::EventSeries, time),
        ::Topic.where(updated_at: time..).or(::Topic.where(id: topics.select(:topic_id))),
        ::Organization.where(updated_at: time..)
      ]
    end

    def changed_since(model, time)
      aliases = ::Alias.where(aliasable_type: model.name, updated_at: time..)

      model.where(updated_at: time..).or(model.where(id: aliases.select(:aliasable_id)))
    end

    def speakers_changed_since(time)
      talks = ::Talk.where(updated_at: time..)

      ::User.where(id: ::UserTalk.where(talk_id: talks.select(:id)).select(:user_id))
    end
  end
end
