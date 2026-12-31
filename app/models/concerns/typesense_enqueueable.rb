# frozen_string_literal: true

module TypesenseEnqueueable
  extend ActiveSupport::Concern

  class_methods do
    def trigger_typesense_job(record, remove)
      if remove
        TypesenseRemoveJob.perform_later(self, typesense_object_id_of(record))
      else
        TypesenseIndexJob.perform_later(record, "typesense_index!")
      end
    end
  end
end
