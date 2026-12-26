class TaskServer::Tools::Base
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

    def input_schema(schema)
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
      new(projects_store:, tasks_store:).call(**arguments)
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
