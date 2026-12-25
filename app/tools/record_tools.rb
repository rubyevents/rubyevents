# frozen_string_literal: true

# Builds the tools that a `Yerba::Record` model declares with `tools do`, by name.
class RecordTools
  MAX_ENUM_SIZE = 30
  MAX_CANDIDATES = 10
  TEXT_LENGTH = 200

  class NotFound < StandardError; end

  def self.all
    Rails.autoloaders.main.eager_load_dir(Rails.root.join("app/models/static"))

    Yerba::Record::Base.descendants.select(&:tools).sort_by(&:name).map { |model| new(model).tools }.reduce({}, :merge)
  end

  attr_reader :model, :singular, :plural, :key

  delegate :search_definition, :lists, :update_definition, :shown_fields, to: :@definition

  def initialize(model)
    @model = model
    @definition = model.tools
    @singular = model.name.demodulize.underscore
    @plural = @singular.pluralize
    @key = model.identity.field
  end

  def tools
    [
      (search_tool if search_definition),
      *lists.map { |list| list_tool(list) },
      (get_tool if @definition.get?),
      (update_tool if update_definition)
    ].compact.to_h { |tool| [tool.new.name, tool] }
  end

  def human_name(name = singular)
    name.to_s.humanize(capitalize: false)
  end

  def human_plural
    human_name.pluralize
  end

  def field_options(field)
    property = model.schema.properties.fetch(field)
    allowed = property[:enum]

    {
      description: property[:description],
      type: property[:type],
      pattern: property[:pattern],
      enum: (allowed if allowed && allowed.size <= MAX_ENUM_SIZE)
    }
  end

  def find!(value)
    model.find_by(key => value) || raise(NotFound, not_found_message(value))
  end

  # By key, any field that identifies the record, or a part of its name when that matches only one
  def find_by_reference!(value)
    names = model.identity.or_by
    record = model.find_by(key => value) || names.lazy.filter_map { |name| model.find_by(name => value) }.first || model.find_by(key => value.parameterize)
    return record if record

    candidates = model.all.select { |candidate| candidate[names.last].to_s.downcase.include?(value.downcase) }
    return candidates.first if candidates.one?

    raise NotFound, not_found_message(value) if candidates.empty?

    raise NotFound, "'#{value}' matches #{candidates.size} #{human_plural}, like #{candidates.first(MAX_CANDIDATES).pluck(key).join(", ")}. Pass the #{key} of one."
  end

  def search(query, filters, period)
    records = model.all.to_a
    records = records.select { |record| matches?(record, query.downcase) } if query.present?
    filters.each { |field, value| records = records.select { |record| record.public_send(field).to_s == value.to_s } }

    from, to = period.map { |date| Date.iso8601(date) if date.present? }
    start_field, end_field = search_definition.period

    records = records.select { |record| (date = record.public_send(end_field)).is_a?(Date) && date >= from } if from
    records = records.select { |record| (date = record.public_send(start_field)).is_a?(Date) && date <= to } if to
    records
  end

  def update!(value, changes)
    record = find!(value)
    path, selector = record.file_path, record.selector

    changes.each { |field, new_value| record[field] = new_value }
    validate_schema!(record.root_record)
    record.save!
    record.instance_exec(&update_definition.after) if update_definition.after

    model.in_file(path).find { |candidate| candidate.selector == selector }
  end

  def summary(record)
    shown_fields.to_h { |field| [field, record[field].presence || record.public_send(field)] }
      .transform_values { |value| value.is_a?(String) ? value.truncate(TEXT_LENGTH) : value.as_json }
      .compact_blank
  end

  private

  def matches?(record, query)
    search_definition.fields.any? do |field|
      Array.wrap(record[field])
        .flat_map { |value| value.is_a?(Hash) ? value.values : value }
        .any? { |value| value.to_s.downcase.include?(query) }
    end
  end

  def validate_schema!(record)
    record.errors.clear
    Yerba::Record::Validations::SchemaValidator.new.validate(record)

    raise Yerba::Record::RecordInvalid.new(record) if record.errors.any?
  end

  def not_found_message(value)
    "#{singular.humanize} '#{value}' not found. Use search_#{plural} to find its #{key}."
  end

  def search_tool
    definition, plural = search_definition, @plural
    fields = definition.fields.map { |field| human_name(field) }.to_sentence(two_words_connector: " or ", last_word_connector: " or ")

    build("search_#{plural}", "Search for #{human_plural} by #{fields}.") do |records|
      parameter :query, description: "Text to look for in the #{fields}. Case-insensitive.", required: false
      definition.filters.each { |field| parameter field, **records.field_options(field), required: false }
      definition.period.zip(["ending on or after", "starting on or before"]).each do |field, condition|
        parameter field, **records.field_options(field), description: "Only #{records.human_plural} #{condition} this date (YYYY-MM-DD)", required: false
      end
      paginated default: 25

      define_method(:execute) do |query: nil, limit: 25, offset: 0, **filters|
        found = records.search(query, filters.except(*definition.period), filters.values_at(*definition.period))

        paginate(plural.to_sym, found, limit: limit, offset: offset) { |record| records.summary(record) }
      rescue Date::Error
        {error: "Invalid date. Pass #{definition.period.to_sentence} as YYYY-MM-DD."}
      end
    end
  end

  def list_tool(list)
    plural = @plural
    owners = RecordTools.new(model.association_class(list.owner))
    names = [owners.key, *owners.model.identity.or_by].map { |name| owners.human_name(name) }
    order = list.newest_first ? "newest first" : "in the order of the data file"

    build("list_#{list.owner}_#{plural}", "List the #{human_plural} of #{list.owner.to_s.match?(/\A[aeiou]/) ? "an" : "a"} #{human_name(list.owner)}, #{order}.") do |records|
      parameter list.owner, description: "#{owners.singular.humanize} #{names.to_sentence(two_words_connector: " or ", last_word_connector: " or ")}"
      paginated default: 50

      define_method(:execute) do |limit: 50, offset: 0, **arguments|
        owner = owners.find_by_reference!(arguments.fetch(list.owner))
        items = owner.public_send(plural).to_a
        items = items.sort_by { |item| item[list.newest_first].to_s }.reverse if list.newest_first

        {
          list.owner => owner[owners.key],
          :file => owner.project_file_path,
          **paginate(plural.to_sym, items, limit: limit, offset: offset) { |item| records.summary(item) }
        }
      rescue NotFound => e
        {error: e.message}
      end
    end
  end

  def get_tool
    key, singular = @key, @singular

    build("get_#{singular}", "Get all fields of one #{human_name}, and the file it is in.") do |records|
      parameter key, **records.field_options(key)

      define_method(:execute) do |**arguments|
        record = records.find!(arguments.fetch(key))

        {:file => record.project_file_path, :line => record.source_line, singular.to_sym => record.to_h}
      rescue NotFound => e
        {error: e.message}
      end
    end
  end

  def update_tool
    key, singular, fields = @key, @singular, update_definition.fields

    build("update_#{singular}", "Update an existing #{human_name}. Only the passed fields change.") do |records|
      annotations read_only_hint: false, destructive_hint: true, idempotent_hint: true
      parameter key, **records.field_options(key)
      fields.each { |field| parameter field, **records.field_options(field), required: false }

      define_method(:execute) do |**arguments|
        changes = arguments.except(key)
        next {error: "Pass at least one field to change: #{fields.to_sentence}."} if changes.empty?

        updated = records.update!(arguments.fetch(key), changes)

        {:updated => changes.keys, :file => updated.project_file_path, singular.to_sym => updated.to_h}
      rescue NotFound, ArgumentError, Yerba::Error => e
        {error: e.message.truncate(1000)}
      end
    end
  end

  def build(tool_name, tool_description, &)
    Class.new(ApplicationTool) do
      description tool_description

      define_method(:name) { tool_name }
    end.tap { |tool| tool.class_exec(self, &) }
  end
end
