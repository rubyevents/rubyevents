# frozen_string_literal: true

module Yerba
  module Record
    module Schema
      extend ActiveSupport::Concern

      class_methods do
        attr_writer :schema_base_class

        def schema_base_class
          @schema_base_class || superclass.try(:schema_base_class) || Schematist::Schema
        end

        # Either a schema class (`schema EventSchema`) or an inline one, named after the model:
        #
        #   schema do
        #     string :link, required: true
        #   end
        #
        #   Static::CFP.schema.name  # => "CFPSchema"
        def schema(schema_class = nil, &block)
          if block
            @schema = Class.new(schema_base_class)
            @schema.name("#{name.demodulize}Schema") if name
            @schema.record_class = self if @schema.respond_to?(:record_class=)
            @schema.class_eval(&block)
            define_schema_methods
          elsif schema_class
            @schema = schema_class
            define_schema_methods
          end

          validates_with Validations::SchemaValidator, on: :create, if: :new_record? if (block || schema_class) && !schema_validated?

          @schema
        end

        def create(**attributes)
          record = new(**attributes)
          record.save!

          unload!

          record
        end

        private

        def schema_validated?
          _validate_callbacks.any? { |callback| callback.filter.is_a?(Validations::SchemaValidator) }
        end

        def define_schema_methods
          @schema.properties.each do |field_name, _property|
            name = field_name.to_s

            define_method(name) { self[name] } unless method_defined?(name)
            define_method(:"#{name}=") { |value| self[name] = value } unless method_defined?(:"#{name}=")
            define_method(:"#{name}?") { self[name].present? } unless method_defined?(:"#{name}?")
          end
        end
      end
    end
  end
end
