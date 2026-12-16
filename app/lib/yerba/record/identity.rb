# frozen_string_literal: true

module Yerba
  module Record
    # How a record is recognized from one commit to the next:
    #
    #   identified_by :id, previously: :old_id              # unique across files, renamed through `old_id`
    #   identified_by :link, within: :event_id              # unique in the file of that event
    #   identified_by within: :event_id                     # the only record in that file
    #   identified_by :id, or_by: %i[video_id title]        # matched by those in its file while it has no id
    #   identified_by :id, owner: :event_id                 # records a move to another event as a change
    #
    module Identity
      extend ActiveSupport::Concern

      Definition = Data.define(:field, :within, :previously, :or_by, :owner) do
        def ignored_fields
          [field, *(previously unless previously.is_a?(Proc))].compact.map(&:to_s)
        end
      end

      class_methods do
        attr_reader :identity

        def identified_by(field = nil, within: [], previously: nil, or_by: [], owner: nil)
          @identity = Definition.new(field: field, within: Array(within), previously: previously, or_by: Array(or_by), owner: owner)
        end
      end

      def identity_key(params = root_record.path_params)
        identity = self.class.identity
        return unless identity
        return identity_scope(params) unless identity.field

        name = identity_name(params) || identity.or_by.filter_map { |field| self[field].presence }.first

        scoped_identity_key(name, params) if name
      end

      def identity_name(params = root_record.path_params)
        field = self.class.identity.field
        return unless field

        self[field].presence || (params[field] unless nested?)
      end

      def previous_identity_keys(params = root_record.path_params)
        previously = self.class.identity.previously
        return [] unless previously

        values = previously.is_a?(Proc) ? instance_exec(&previously) : self[previously]

        Array(values).compact_blank.map { |name| scoped_identity_key(name, params) }
      end

      private

      def scoped_identity_key(name, params)
        [identity_scope(params), name].compact_blank.join("/")
      end

      def identity_scope(params)
        params.values_at(*self.class.identity.within).compact.first
      end

      def root_record
        nested? ? parent.send(:root_record) : self
      end
    end
  end
end
