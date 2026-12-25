# frozen_string_literal: true

require "generators/tool_generation"
require "json"
require "mcp"

class MCPServer
  NAME = "rubyevents-mcp"
  VERSION = "1.0.0"
  INSTRUCTIONS = <<~TEXT
    Tools for the RubyEvents data files in data/, which hold Ruby conferences, meetups, talks and speakers.
    Tools starting with search_, list_ and get_ only read. Use search_* to find an id or slug, then get_* for all its fields and list_* for what belongs to it.
    Tools starting with create_ add new files and keep existing ones. Tools starting with save_ add an entry or update the existing one.
    Tools starting with update_ change fields of an existing entry.
    Create a series before its events, and an event before its talks, schedule, venue, sponsors, involvements and CFPs.
  TEXT

  attr_reader :tools

  delegate :handle, to: :server

  def self.run(...)
    new(...).run
  end

  def initialize(tools: nil, log: $stderr)
    @tools = tools || discover_tools
    @log = log
  end

  def run
    @log.puts "MCP Server started with #{@tools.size} tools"

    MCP::Server::Transports::StdioTransport.new(server).open
  end

  private

  def server
    @server ||= MCP::Server.new(
      name: NAME,
      version: VERSION,
      instructions: INSTRUCTIONS,
      capabilities: {tools: {}},
      tools: @tools.map { |name, tool_class| build_tool(name, tool_class) },
      configuration: MCP::Configuration.new(exception_reporter: method(:report_exception))
    )
  end

  def build_tool(name, tool_class)
    respond = method(:call_tool)

    MCP::Tool.define(
      name: name,
      description: tool_class.description,
      input_schema: tool_class.new.parameters_schema,
      annotations: tool_class.try(:annotations)
    ) do |server_context:, **arguments|
      respond.call(tool_class, arguments)
    end
  end

  def call_tool(tool_class, arguments)
    Yerba::Record::Base.descendants.each(&:unload!)

    tool_response(tool_class.new.call(**arguments))
  rescue => e
    tool_response({error: e.message})
  end

  def tool_response(output)
    text = output.is_a?(String) ? output : JSON.pretty_generate(output)

    MCP::Tool::Response.new([{type: "text", text: text}], error: output.is_a?(Hash) && output.key?(:error))
  end

  def report_exception(exception, _context)
    @log.puts "#{exception.class}: #{exception.message}"
  end

  def discover_tools
    discovered_tools = Dir[Rails.root.join("app/tools/**/*_tool.rb")].excluding(Rails.root.join("app/tools/application_tool.rb").to_s).each_with_object({}) do |file, tools|
      require file
      class_name = File.basename(file, ".rb").camelize
      tool_class = class_name.constantize
      tools[tool_name(class_name)] = tool_class
    end

    discovered_tools.merge!(RecordTools.all)

    # Load all the generators, create a tool class associated with each one and
    # then add them to the tools hash
    Rails::Generators.sorted_groups
    # SeriesGenerator creates a series rather than belonging to an event, so it
    # doesn't inherit from Generators::EventBase and isn't found via descendants.
    generators = Generators::EventBase.descendants + [SeriesGenerator, SpeakerGenerator]
    tool_classes = ToolGeneration.generate_tools(generators)
    tool_classes.each.with_object(discovered_tools) do |klass, tools|
      tools[tool_name(klass.name)] = klass
    end
  end

  def tool_name(class_name)
    class_name.underscore.sub(/_tool$/, "")
  end
end
