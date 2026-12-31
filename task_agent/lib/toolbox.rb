class Toolbox
  def initialize(*sources)
    @sources = sources
    @owners = {}
  end

  def definitions
    @sources.flat_map do |source|
      source.definitions.each { |tool| @owners[tool[:name]] = source }
    end
  end

  # A tool nobody owns counts as destructive.
  def destructive?(name) = @owners[name]&.destructive?(name) != false

  # The first source that recognizes the input describes it.
  def describe(input) = @sources.lazy.filter_map { |source| source.describe(input) }.first

  def call(name, input)
    owner = @owners[name]
    owner ? owner.call(name, input) : ["There is no tool called #{name}.", true]
  end
end
