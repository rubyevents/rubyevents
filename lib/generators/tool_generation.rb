require "rails/generators"

class ToolGeneration
  TOOL_OPTION_GROUPS = ["Fields", "Options"].freeze

  # Generates RubyLLM tool classes for each provided generator
  #
  # @param generators [Array<Generators::EventBase>]
  # @return [Array<RubyLLM::Tool>]
  def self.generate_tools(generators)
    generators.map do |klass|
      # Grab the generator's options that we've defined manually so that they
      # can be provided as params to the new tool class.
      options = klass.class_options.select do |option_key, option|
        TOOL_OPTION_GROUPS.include?(option.group)
      end

      generator_type = klass.name.gsub("Generator", "").downcase
      name = tool_name(klass, generator_type)
      description = tool_description(klass, generator_type)

      tool = Class.new(ApplicationTool) do
        annotations read_only_hint: false, destructive_hint: true, open_world_hint: true
        description ToolGeneration.without_flags(description)

        options.each do |option_key, option|
          # Document each parameter for the tool using what is defined on the
          # corresponding generator option
          parameter(
            option_key.to_sym,
            description: ToolGeneration.without_flags(option.description),
            enum: option.enum,
            required: option.required,
            type: (option.type == :numeric) ? :number : option.type
          )
        end
      end

      # If an argument's value is provided, ensure that it gets passed to the
      # generator in the correct format. If it is not provided, discard it to
      # ensure fallback values in the generator code are used properly.
      argument_handling_code = options.map do |option_key, option|
        <<~METHOD
          if #{option_key}
            cli_options << ["#{option.switch_name}", *Array.wrap(#{option_key})]
          end
        METHOD
      end.join("\n")

      execute_method = <<~RUBY
        def execute(#{execute_params(options)})
          cli_options = []
          #{argument_handling_code}

          output = StringIO.new
          original_stdout = $stdout
          original_stderr = $stderr
          $stdout = output
          $stderr = output
          begin
            Rails::Generators.invoke(
              "#{generator_type}",
              [*cli_options.flatten, "--skip"],
              behavior: :invoke,
              debug: true
            )
          rescue Thor::Error => e
            return {error: ToolGeneration.without_flags([output.string.strip.presence, e.message].compact.join("\n"))}
          ensure
            $stdout = original_stdout
            $stderr = original_stderr
          end

          output.string
        end
      RUBY

      tool.class_eval(execute_method)

      Object.const_set(:"#{name.camelize}Tool", tool)
      tool
    end
  end

  def self.execute_params(options)
    required_params = options.select { |k, v| v.required }.keys.map { |k| "#{k}:" }
    optional_params = options.reject { |k, v| v.required }.keys.map { |k| "#{k}: nil" }
    (required_params + optional_params).join(", ")
  end
  private_class_method :execute_params

  def self.without_flags(text)
    text&.gsub(/--([a-z][a-z_-]*)/) { $1.tr("-", "_") }
  end

  def self.tool_name(klass, generator_type)
    klass.const_get(:TOOL_NAME, false)
  rescue NameError
    "generate_#{generator_type}"
  end
  private_class_method :tool_name

  # Grabs the generator's TOOL_DESC to use for the RubyLLM::Tool `description`. If that
  # constant is not defined, we fall back to a generic value.
  def self.tool_description(klass, generator_type)
    klass.const_get(:TOOL_DESC, false)
  rescue NameError
    "Runs the #{generator_type} generator."
  end
  private_class_method :tool_description
end
