require "yaml"

class Skills
  def initialize(folder)
    @skills = Dir[File.join(folder, "*", "SKILL.md")].sort.to_h do |path|
      _, header, body = File.read(path).split(/^---\s*$/, 3)
      info = YAML.safe_load(header)
      [info.fetch("name"), {description: info.fetch("description"), body: body.strip}]
    end
  end

  def definitions
    return [] if @skills.empty?

    list = @skills.map { |name, skill| "- #{name}: #{skill[:description]}" }.join("\n")
    [{
      name: "load_skill",
      description: "Get the full instructions for a skill. If a request matches one of these, " \
                   "load it first and follow it:\n#{list}",
      input_schema: {type: "object", required: ["name"],
                     properties: {name: {type: "string", enum: @skills.keys}}}
    }]
  end

  def destructive?(_tool) = false # loading instructions changes nothing

  def describe(_input) = nil

  def call(_tool, input)
    skill = @skills[input[:name]]
    skill ? [skill[:body], false] : ["There is no skill named #{input[:name]}.", true]
  end
end
