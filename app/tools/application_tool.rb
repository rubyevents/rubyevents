# frozen_string_literal: true

class ApplicationTool < RubyLLM::Tool
  MAX_LIMIT = 100

  def self.annotations(**hints)
    @annotations ||= {read_only_hint: true, destructive_hint: false, open_world_hint: false}
    @annotations.merge!(hints)
  end

  def self.parameter(name, enum: nil, pattern: nil, **options)
    super(name, **options)

    parameter_constraints[name.to_s] = {"enum" => enum, "pattern" => pattern}.compact
  end

  def self.parameter_constraints
    @parameter_constraints ||= {}
  end

  def self.paginated(default:)
    parameter :limit, description: "Maximum number of results to return (default: #{default}, at most #{MAX_LIMIT})", type: "integer", required: false
    parameter :offset, description: "Number of results to skip, to get the next page (default: 0)", type: "integer", required: false
  end

  def parameters_schema
    @parameters_schema_with_constraints ||= super.deep_dup.tap do |schema|
      self.class.parameter_constraints.each { |name, constraints| schema["properties"][name].merge!(constraints) }
    end
  end

  private

  def paginate(key, records, limit:, offset:, &block)
    records = records.to_a
    offset = offset.clamp(0..)
    page = records.drop(offset).first(limit.clamp(1, MAX_LIMIT))
    next_offset = offset + page.size

    result = {:total_count => records.size, key => page.map(&block)}

    if page.any? && next_offset < records.size
      result[:hint] = "Showing #{offset + 1} to #{next_offset} of #{records.size}. Narrow the request, or pass offset: #{next_offset} for more."
    end

    result
  end
end
