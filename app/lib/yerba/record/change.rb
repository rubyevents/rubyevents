# frozen_string_literal: true

module Yerba
  module Record
    # One entry of `Changes`. `action` is "added", "updated", "renamed" or "removed".
    #
    # An update names its `field`. Its `from` and `to` are nil when the field holds records with their own entries.
    # A rename has the previous and the new key as its `from` and `to`. An addition has the record's values as its `to`,
    # a removal as its `from`, without the fields that hold records with their own entries.
    #
    Change = Data.define(:record_type, :key, :action, :field, :from, :to, :commit) do
      def initialize(record_type:, key:, action:, commit:, field: nil, from: nil, to: nil)
        super
      end

      def added? = action == "added"
      def updated? = action == "updated"
      def renamed? = action == "renamed"
      def removed? = action == "removed"

      def date = commit.date
    end
  end
end
