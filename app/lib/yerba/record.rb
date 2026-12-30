# frozen_string_literal: true

module Yerba
  module Record
    MODELS_LOCK = Monitor.new

    def self.models_loader=(loader)
      MODELS_LOCK.synchronize do
        @models_loader = loader
        @models_loaded = false
      end
    end

    def self.load_models!
      return if @models_loaded

      MODELS_LOCK.synchronize do
        return if @models_loaded || @models_loading

        begin
          @models_loading = true
          @models_loader&.call
          @models_loaded = true
        ensure
          @models_loading = false
        end
      end
    end

    def self.validate_all(models = validated_models, context: :lint)
      Validations.caching do
        models.flat_map do |model|
          model.all.flat_map { |record| record.valid?(context) ? [] : record.errors.objects.dup }
        end
      end
    end

    def self.validate_file(path, context: :lint)
      Validations.caching do
        records_in_file(path).flat_map { |record| record.valid?(context) ? [] : record.errors.objects.dup }
      end
    end

    def self.records_in_file(path)
      load_models!

      path = File.expand_path(path.to_s)
      model = Base.descendants.find { |klass| klass.path && klass.path_pattern.match(path) }

      model ? with_nested(model.in_file(path).to_a) : []
    end

    def self.with_nested(records)
      load_models!

      records.flat_map do |record|
        nested = Associations.nested_owners.values.flatten(1).select { |owner, _name| owner == record.class.name }
        children = nested.flat_map { |_owner, name| record.public_send(name).to_a }

        [record, *with_nested(children)]
      end
    end

    # One validator after the other, since a fix can depend on what an earlier one changed in the whole file.
    # Saving can reorder a file, so its records are read again before the next validator.
    def self.fix_all(records = nil, models: validated_models, only: nil)
      groups = records ? records.to_a.group_by(&:class) : models.index_with(nil)

      skipping_unparseable_files do
        groups.flat_map do |model, group|
          group ||= model.all.to_a

          fixers(model, only: only).flat_map do |validator|
            fixes = fix_with(validator, group)
            group = reload(model, group) if fixes.any?

            fixes
          end
        end
      end
    end

    def self.fixers(model, only: nil)
      validators = model._validate_callbacks.map(&:filter).select { |validator| validator.respond_to?(:fix) }
      return validators unless only

      validators.select { |validator| Array(only).any? { |klass| validator.is_a?(klass) } }
    end

    def self.reload(model, records)
      records.uniq { |record| record.document.object_id }.flat_map do |record|
        records_in_document(record.document, record.root_record.class, path: record.file_path).select { |other| other.instance_of?(model) }
      end
    end

    def self.records_in_document(document, model, path: document.path)
      with_nested(model.in_file(path, document: document).to_a)
    end

    # The records of a document, nested ones included, that aren't in its file like this yet
    def self.changed_records(document, model)
      return [] unless document.changed? && document.path && !document.stale?

      saved = with_nested(model.in_file(document.path).to_a).map { |record| [record.class, record.own_attributes] }.tally

      records_in_document(document, model).reject do |record|
        key = [record.class, record.own_attributes]

        saved[key] -= 1 if saved[key].to_i.positive?
      end
    end

    def self.skipping_unparseable_files
      previous = Thread.current[:yerba_record_skipped_files]
      Thread.current[:yerba_record_skipped_files] = previous || Set.new

      yield
    ensure
      Thread.current[:yerba_record_skipped_files] = previous
    end

    def self.skip_file?(path, error)
      skipped = Thread.current[:yerba_record_skipped_files]
      return false unless skipped

      warn "Skipped #{path}: #{error.message}" if skipped.add?(path)

      true
    end

    def self.fix_with(validator, records)
      Validations.caching do
        fixes = records.filter_map do |record|
          changes = validator.fix(record).to_i

          [record, validator, changes] if changes.positive?
        end

        fixed = fixes.map(&:first)
        Collection.new(record_class: fixed.first.class, records: fixed).files.each { |file| file.save!(validate: false) } if fixed.any?

        fixes
      end
    end

    def self.validated_models
      load_models!

      models = [*Base.descendants, *FileRecord.descendants]

      models.select { |model| (model.path || Associations.nested_owners.key?(model.name)) && model.validated? }
    end
  end
end
