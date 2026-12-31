# frozen_string_literal: true

class TypesenseRemoveJob < ApplicationJob
  queue_as :default

  # The record is still visible until the transaction that destroys it commits, and would be indexed again.
  self.enqueue_after_transaction_commit = true

  def perform(model, document_id)
    return unless Search::Backend::Typesense.available?

    if (record = model.find_by(id: document_id))
      record.typesense_index!
    else
      Search::Backend::Typesense::Indexer.remove_document(model, document_id)
    end
  end
end
