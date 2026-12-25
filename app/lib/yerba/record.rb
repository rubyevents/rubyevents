# frozen_string_literal: true

module Yerba
  module Record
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
      path = File.expand_path(path.to_s)
      model = Base.descendants.find { |klass| klass.path && klass.path_pattern.match(path) }

      model ? with_nested(model.in_file(path).to_a) : []
    end

    def self.with_nested(records)
      records.flat_map do |record|
        nested = Associations.nested_owners.values.flatten(1).select { |owner, _name| owner == record.class.name }
        children = nested.flat_map { |_owner, name| record.public_send(name).to_a }

        [record, *with_nested(children)]
      end
    end

    # One validator after the other, since a fix can depend on what an earlier one changed in the whole file
    def self.fix_all(records = nil, models: validated_models, only: nil)
      records = records ? records.to_a : models.flat_map { |model| model.all.to_a }

      records.group_by(&:class).flat_map do |model, group|
        validators = model.validators.select { |validator| validator.respond_to?(:fix) }
        validators = validators.select { |validator| Array(only).any? { |klass| validator.is_a?(klass) } } if only

        validators.flat_map { |validator| fix_with(validator, group) }
      end
    end

    def self.fix_with(validator, records)
      Validations.caching do
        fixes = records.filter_map do |record|
          changes = validator.fix(record).to_i

          [record, validator, changes] if changes.positive?
        end

        fixed = fixes.map(&:first)
        Collection.new(record_class: fixed.first.class, records: fixed).save!(validate: false) if fixed.any?

        fixes
      end
    end

    def self.validated_models
      models = [*Base.descendants, *FileRecord.descendants]

      models.select { |model| (model.path || Associations.nested_owners.key?(model.name)) && model.validated? }
    end
  end
end
