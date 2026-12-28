# frozen_string_literal: true

class Search::Backend::Typesense
  module FacetCollection
    def refresh
      ensure_collection!

      documents = facet_documents
      collection.documents.import(documents, action: "upsert") if documents.any?

      current = documents.map { |document| document[:id] }.to_set
      stale = collection.documents.export(include_fields: "id").each_line.map { |line| JSON.parse(line)["id"] }.reject { |id| current.include?(id) }
      stale.each { |id| collection.documents[id].delete }
    end
  end
end
