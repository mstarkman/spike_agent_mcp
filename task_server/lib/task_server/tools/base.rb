class TaskServer::Tools::Base
  TYPES = {"string" => [String, "a string"], "integer" => [Integer, "an integer"]}

  class << self
    def tool_name(name = nil)
      return @name if name.nil?

      @name = name
    end

    def tool_description(description)
      @description = description
    end

    def set_read_only_hint
      @read_only_hint = true
    end

    def set_destructive_hint
      @destructive_hint = true
    end

    # For tools that add something but never change or remove what's there.
    def set_additive_hint
      @destructive_hint = false
    end

    def input_schema(schema = nil)
      return @input_schema if schema.nil?

      @input_schema = schema
    end

    def metadata
      {
        name: @name,
        description: @description,
        annotations:,
        inputSchema: @input_schema
      }
    end

    def annotations
      {}.tap do |h|
        h[:readOnlyHint] = @read_only_hint if defined?(@read_only_hint)

        if defined?(@destructive_hint)
          h[:readOnlyHint] = false
          h[:destructiveHint] = @destructive_hint
        end
      end
    end

    def call(projects_store:, tasks_store:, **arguments)
      check_arguments(arguments)
      new(projects_store:, tasks_store:).call(**arguments)
    end

    private

    def check_arguments(arguments)
      properties = @input_schema.fetch(:properties, {})
      required = @input_schema.fetch(:required, []).map(&:to_sym)

      missing = required.find { |name| !arguments.key?(name) }
      raise TaskServer::ToolError, "Missing required argument: #{missing}." if missing

      arguments.each do |name, value|
        unless properties.key?(name)
          takes = properties.empty? ? "no arguments" : properties.keys.join(", ")
          raise TaskServer::ToolError, "Unknown argument: #{name}. #{@name} takes #{takes}."
        end

        type, label = TYPES.fetch(properties[name][:type])
        raise TaskServer::ToolError, "#{name} must be #{label}." unless value.is_a?(type)
      end
    end
  end

  def initialize(projects_store:, tasks_store:)
    @projects_store = projects_store
    @tasks_store = tasks_store
  end

  def call(**arguments)
    raise NotImplementedError, "You must implement the #call method"
  end
end
