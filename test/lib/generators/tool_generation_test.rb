require "test_helper"
require "generators/event_base"
require "generators/tool_generation"

class ToolGenerationTest < ActiveSupport::TestCase
  GENERATOR_NAME = "Sample"
  GENERATED_TOOL_CONST = :"Generate#{GENERATOR_NAME}Tool"

  teardown do
    # Even though we're using an anonymous generator class here in the test, we
    # still want to clean up the class constant set by the method under test itself
    if Object.const_defined?(GENERATED_TOOL_CONST)
      Object.send(:remove_const, GENERATED_TOOL_CONST)
    end

    # Remove the generator so it doesn't leak into other tests
    @generated_generators&.each do |gen|
      Rails::Generators.subclasses.delete(gen)
    end
  end

  test "returns a RubyLLM::Tool subclass for each given generator" do
    tools = ToolGeneration.generate_tools([build_generator])

    assert_equal 1, tools.size
    assert_operator tools.first, :<, RubyLLM::Tool
  end

  test "sets the tool's description from the generator's TOOL_DESC constant" do
    generator = build_generator(tool_desc: "Do the sample thing.")

    tool = ToolGeneration.generate_tools([generator]).first

    assert_equal "Do the sample thing.", tool.description
  end

  test "falls back to a generic description when the generator has no TOOL_DESC" do
    generator = build_generator(tool_desc: nil)

    tool = ToolGeneration.generate_tools([generator]).first

    assert_equal "Runs the sample generator.", tool.description
  end

  test "builds tool parameters from the generator's Fields and Options class_options" do
    tool = ToolGeneration.generate_tools([build_generator]).first

    assert_equal %i[event_series event title tags kind duration alternate_format], tool.declared_parameters.keys

    title_param = tool.declared_parameters[:title]
    assert_equal "string", title_param.type.to_s
    assert_equal "Title of the thing", title_param.description
    assert title_param.required

    tags_param = tool.declared_parameters[:tags]
    assert_equal "array", tags_param.type.to_s
    refute tags_param.required

    kind_param = tool.declared_parameters[:kind]
    assert_equal "string", kind_param.type.to_s
    assert_equal "Kind of the thing", kind_param.description
    refute kind_param.required
  end

  test "maps Thor numeric options to JSON schema numbers" do
    tool = ToolGeneration.generate_tools([build_generator]).first

    assert_equal "number", tool.new.parameters_schema.dig("properties", "duration", "type")
  end

  test "excludes the generator's default framework options" do
    tool = ToolGeneration.generate_tools([build_generator]).first

    refute_includes tool.declared_parameters.keys, :force
    refute_includes tool.declared_parameters.keys, :skip_collision_check
  end

  test "registers a Generate<Type>Tool constant for the generator" do
    tool = ToolGeneration.generate_tools([build_generator]).first

    assert_equal tool, Object.const_get(GENERATED_TOOL_CONST)
  end

  test "captures output from the generator's say calls so the MCP client can read it" do
    tool = ToolGeneration.generate_tools([build_generator]).first

    output = tool.new.execute(event: "rbqconf-2026", title: "The Thing")

    assert_includes output, "Talk created successfully!"
  end

  test "lists the allowed values of enum options in the schema" do
    tool = ToolGeneration.generate_tools([build_generator]).first

    assert_equal %w[foo bar], tool.new.parameters_schema.dig("properties", "kind", "enum")
  end

  test "names the tool after the generator's TOOL_NAME" do
    generator = build_generator
    generator.const_set(:TOOL_NAME, "save_sample")

    tool = ToolGeneration.generate_tools([generator]).first

    assert_equal "SaveSampleTool", tool.name
  ensure
    Object.send(:remove_const, :SaveSampleTool) if Object.const_defined?(:SaveSampleTool)
  end

  test "returns generator errors as an error, without command line flags" do
    generator = build_generator(tool_desc: "Do it with --some-flag.")
    generator.define_method(:fail_generator) { raise Thor::Error, "No value for '--start-date'" }

    tool = ToolGeneration.generate_tools([generator]).first
    result = tool.new.execute(event: "rbqconf-2026", title: "The Thing")

    assert_equal "Do it with some_flag.", tool.description
    assert_includes result[:error], "No value for 'start_date'"
  end

  test "keeps an existing file instead of asking to overwrite it" do
    Dir.mktmpdir do |directory|
      path = File.join(directory, "sample.yml")
      File.write(path, "existing")

      generator = build_generator
      generator.define_method(:create_sample_file) { create_file path, "generated" }
      tool = ToolGeneration.generate_tools([generator]).first

      output = tool.new.execute(event: "rbqconf-2026", title: "The Thing")

      assert_match(/skip\s+#{Regexp.escape(path)}/, output)
      assert_equal "existing", File.read(path)
    end
  end

  private

  # Builds an anonymous Generators::EventBase subclass with one string, one array,
  # one enum and one numeric field option. Sets TOOL_DESC if provided.
  def build_generator(tool_desc: "Do the sample thing.")
    generator = Class.new(Generators::EventBase) do
      class_option :title, type: :string, desc: "Title of the thing", group: "Fields", required: true
      class_option :tags, type: :array, desc: "Tags for the thing", group: "Fields"
      class_option :kind, type: :string, enum: %w[foo bar], desc: "Kind of the thing", group: "Fields"
      class_option :duration, type: :numeric, desc: "Duration of the thing", group: "Fields"
      class_option :alternate_format, type: :string, desc: "Alternate format of the thing", group: "Options"

      def emit_success
        say("Talk created successfully!", :green)
      end

      def emit_error
        say_error("Oh no! Error!", :red)
      end
    end

    generator.define_singleton_method(:name) { "#{GENERATOR_NAME}Generator" }
    generator.instance_variable_set(:@namespace, GENERATOR_NAME.downcase)
    @generated_generators ||= []
    @generated_generators << generator
    generator.const_set(:TOOL_DESC, tool_desc) if tool_desc
    Rails::Generators.subclasses << generator

    generator
  end
end
