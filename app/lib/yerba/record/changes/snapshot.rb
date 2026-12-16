# frozen_string_literal: true

module Yerba
  module Record
    class Changes
      # The records in one version of a file, reduced to what `Changes` compares.
      module Snapshot
        Entry = Data.define(:model, :key, :name, :previous_keys, :alternatives, :owner, :fields, :references, :file)

        def self.entries(model, content, path)
          params = model.path_params_for(path) || {}
          records = model.parse(content, path: path).flat_map { |record| [record, *nested_records(record)] }
          records.select! { |record| record.to_h.is_a?(Hash) && record.identity_key(params) }

          keys = Hash.new(0)

          records.map do |record|
            key = record.identity_key(params)
            occurrence = keys[[record.class, key]] += 1

            entry(record, params, (occurrence == 1) ? key : "#{key}##{occurrence}")
          end
        end

        def self.nested_records(record)
          record.class.nested_associations.flat_map do |name, class_name|
            next [] if class_name == record.class.name || !record.key?(name) || !class_name.constantize.identity

            record.public_send(name).flat_map { |nested| [nested, *nested_records(nested)] }
          end
        end

        def self.entry(record, params, key)
          model = record.class
          references = model.nested_associations.select { |_name, class_name| class_name.constantize.identity }.keys.map(&:to_s)

          Entry.new(
            model: model,
            key: key,
            name: record.identity_name(params),
            previous_keys: record.previous_identity_keys(params),
            alternatives: model.identity.or_by.to_h { |field| [field, record[field].presence] },
            owner: params[model.identity.owner],
            fields: record.to_h.except(*model.identity.ignored_fields),
            references: references,
            file: nil
          )
        end
      end
    end
  end
end
