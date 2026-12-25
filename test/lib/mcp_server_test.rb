require "test_helper"

class MCPServerTest < ActiveSupport::TestCase
  include StaticDataSandbox

  class EchoTool < RubyLLM::Tool
    description "Echoes the given message."
    parameter :message, description: "Message to echo"
    parameter :times, description: "How often to repeat it", type: "integer", required: false

    def execute(message:, times: 1)
      {echo: [message] * times}
    end
  end

  class FailingTool < RubyLLM::Tool
    description "Always fails."

    def execute
      raise "boom"
    end
  end

  class InProcessTransport
    def initialize(server)
      @server = server
    end

    def request(message, version:, timeout: nil, headers: {})
      JSON.parse(JSON.generate(@server.handle(JSON.parse(JSON.generate(message), symbolize_names: true))))
    end

    def notify(message, version:)
      @server.handle(JSON.parse(JSON.generate(message), symbolize_names: true))
    end

    def cancel(notification, version:)
    end

    def close
    end
  end

  def self.discovered_server
    @discovered_server ||= MCPServer.new(log: StringIO.new)
  end

  setup do
    @server = MCPServer.new(tools: {"echo" => EchoTool, "failing" => FailingTool}, log: StringIO.new)
    @client = mcp_client(@server)
  end

  teardown do
    @client.close
  end

  test "discovers every tool in app/tools and every generator tool" do
    tool_names = self.class.discovered_server.tools.keys
    app_tool_names = Dir[Rails.root.join("app/tools/**/*_tool.rb")].map { |file| File.basename(file, "_tool.rb") } - ["application"]

    assert_empty app_tool_names - tool_names
    refute_includes tool_names, "application"
    assert_includes tool_names, "create_event"
    assert_includes tool_names, "create_series"
    assert_includes tool_names, "create_talk"
  end

  test "exposes the series generator as a tool" do
    series_tool = self.class.discovered_server.tools["create_series"]

    assert_equal SeriesGenerator::TOOL_DESC, series_tool.description
    assert_equal(
      %i[series name kind parent description website language default_country_code location timezone meetup luma kommunity],
      series_tool.declared_parameters.keys
    )
    assert_equal %w[name series], series_tool.new.parameters_schema["required"].sort
  end

  test "lists every discovered tool with its input schema" do
    server = self.class.discovered_server
    tools = mcp_client(server).tools

    assert_equal server.tools.keys, tools.map(&:name)

    tools.each do |tool|
      assert tool.description.present?, "#{tool.name} is missing a description"
      assert_equal server.tools[tool.name].new.parameters_schema, tool.parameters_schema
    end

    search_events = tools.find { |tool| tool.name == "search_events" }
    assert_equal %w[query start_date end_date kind limit offset].sort, search_events.parameters_schema["properties"].keys.sort
    assert_equal [], search_events.parameters_schema["required"]
  end

  test "names every tool after what it does" do
    assert_empty self.class.discovered_server.tools.keys.without("generate_sample").grep_v(/\A(search|list|get|geocode|create|save|update)_/)
  end

  test "annotates which tools only read" do
    response = self.class.discovered_server.handle({jsonrpc: "2.0", id: 1, method: "tools/list"})
    read_only = response[:result][:tools].to_h { |tool| [tool[:name], tool[:annotations][:readOnlyHint]] }

    assert_equal read_only.keys.grep(/\A(create|save|update)_/).sort, read_only.reject { |_, value| value }.keys.without("generate_sample").sort
  end

  test "lists declared parameters as JSON schema properties" do
    echo = @client.tools.find { |tool| tool.name == "echo" }

    assert_equal "Echoes the given message.", echo.description
    assert_equal(
      {
        "message" => {"type" => "string", "description" => "Message to echo"},
        "times" => {"type" => "integer", "description" => "How often to repeat it"}
      },
      echo.parameters_schema["properties"]
    )
    assert_equal ["message"], echo.parameters_schema["required"]
  end

  test "calls a tool with the given arguments" do
    result = @client.echo(message: "hi", times: 2)

    refute result.error?
    assert_equal({"echo" => ["hi", "hi"]}, JSON.parse(result.text))
  end

  test "reports invalid tool arguments as an error result" do
    result = @client.echo(times: 2)

    assert result.error?
    assert_equal "Missing required arguments: message", result.text
  end

  test "reports tool failures as an error result" do
    result = @client.failing

    assert result.error?
    assert_equal({"error" => "boom"}, JSON.parse(result.text))
  end

  test "reports arguments of the wrong type as an error result" do
    result = @client.echo(message: "hi", times: "two")

    assert result.error?
    assert_equal "Invalid arguments: value at `/times` is not an integer", result.text
  end

  test "reports unknown arguments as an error result" do
    result = @client.echo(message: "hi", volume: 11)

    assert result.error?
    assert_equal "Invalid arguments: object property at `/volume` is a disallowed additional property", result.text
  end

  test "returns an error for unknown tools" do
    response = @server.handle({jsonrpc: "2.0", id: 1, method: "tools/call", params: {name: "nope"}})

    assert_equal(-32602, response[:error][:code])
  end

  test "reads data files that changed since the last call" do
    with_static_data_dir do |root|
      client = mcp_client(MCPServer.new(tools: RecordTools.all.slice("search_event_series"), log: StringIO.new))

      assert_equal [], JSON.parse(client.search_event_series(query: "testconf").text)["event_series"]

      FileUtils.mkdir_p(File.join(root, "data/testconf"))
      File.write(File.join(root, "data/testconf/series.yml"), <<~YAML)
        ---
        id: "testconf"
        name: "TestConf"
        kind: "conference"
      YAML

      assert_equal ["testconf"], JSON.parse(client.search_event_series(query: "testconf").text)["event_series"].pluck("id")
    ensure
      client&.close
    end
  end

  test "run serves the tools over stdio" do
    responses = run_over_stdio(<<~JSONL)
      {"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"test","version":"1.0.0"}}}
      {"jsonrpc":"2.0","method":"notifications/initialized"}
      {"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"echo","arguments":{"message":"hi"}}}
      not json
    JSONL

    assert_equal 3, responses.size
    assert_equal "2025-06-18", responses.first.dig("result", "protocolVersion")
    assert_equal({"tools" => {}}, responses.first.dig("result", "capabilities"))
    assert_equal "rubyevents-mcp", responses.first.dig("result", "serverInfo", "name")
    assert_equal({"echo" => ["hi"]}, JSON.parse(responses.second.dig("result", "content", 0, "text")))
    assert_equal(-32700, responses.last.dig("error", "code"))
  end

  private

  def run_over_stdio(input)
    original_stdin = $stdin
    $stdin = StringIO.new(input)

    output, = capture_io do
      MCPServer.run(tools: {"echo" => EchoTool}, log: StringIO.new)
    end

    output.lines.map { |line| JSON.parse(line) }
  ensure
    $stdin = original_stdin
  end

  def mcp_client(server)
    RubyLLM.mcp(name: "rubyevents", transport: InProcessTransport.new(server))
  end
end
