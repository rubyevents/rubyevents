# frozen_string_literal: true

module Generators
  # Generators write what they were given, even when a validation fails. The errors are printed to be fixed in the
  # file, and `bin/rails validate:all` still fails on them. Input the YAML schema rejects raises instead, and the file
  # stays as it was.
  #
  module ReportsValidationErrors
    private

    def save_and_report_errors(target, records = [target])
      messages = Array(records).flat_map { |record| record.valid? ? [] : record.errors.full_messages }

      target.save!(validate: false)

      messages.uniq.each { |message| say_error("Written, but needs fixing: #{message}", :yellow) }
    end
  end
end
