# frozen_string_literal: true

module Yerba
  module Record
    # Declares which tools an agent gets for a model. `RecordTools` builds them, with the descriptions, types and
    # allowed values from the model's schema:
    #
    #   tools do
    #     show :id, :title                                      # the fields in search and list results
    #     search :title, filter: :kind                          # search_talks(query:, kind:)
    #     list_by :event                                        # list_event_talks(event:)
    #     get                                                   # get_talk(id:)
    #     update :title, :kind, after: -> { ... }               # update_talk(id:, title:, kind:), the block runs on the saved record
    #   end
    #
    # `search` takes a start and an end field with `during:`, to find the records in a date range. `list_by` takes what
    # `belongs_to` and `references` declare, and sorts with `newest_first:` instead of keeping the order of the file.
    #
    module Tools
      extend ActiveSupport::Concern

      class Definition
        Search = Data.define(:fields, :filters, :period)
        List = Data.define(:owner, :newest_first)
        Update = Data.define(:fields, :after)

        attr_reader :shown_fields, :search_definition, :lists, :update_definition

        def initialize(&)
          @shown_fields = []
          @lists = []

          instance_eval(&)
        end

        def show(*fields)
          @shown_fields = fields
        end

        def search(*fields, filter: [], during: [])
          @search_definition = Search.new(fields: fields, filters: Array(filter), period: during)
        end

        def list_by(owner, newest_first: nil)
          @lists << List.new(owner: owner, newest_first: newest_first)
        end

        def get
          @get = true
        end

        def get? = @get == true

        def update(*fields, after: nil)
          @update_definition = Update.new(fields: fields, after: after)
        end
      end

      class_methods do
        def tools(&block)
          @tools = Definition.new(&block) if block

          @tools
        end
      end
    end
  end
end
