# frozen_string_literal: true

module Generators
  # Generators write what they were given, even when it's invalid, so no input is lost. The errors are printed to be
  # fixed in the file, and `bin/rails validate:all` still fails on them.
  #
  module ReportsValidationErrors
    private

    # `target` is what gets saved: a record, or the collection the records are in
    def save_and_report_errors(target, records = [target])
      messages = Array(records).flat_map { |record| record.valid? ? [] : record.errors.full_messages }

      target.save!(validate: false)

      messages.uniq.each { |message| say_error("Written, but needs fixing: #{message}", :yellow) }
    end
  end
end
