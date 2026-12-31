# Asks you before a destructive tool runs.
class Approval
  # Called at the start of each request, so "all" never carries over.
  def reset = @allow_all = false

  # Returns nil when the call may go ahead, or the reason it may not.
  # The block looks up the task's title. It only runs if we're really going to ask.
  def refusal(name, input)
    return if @allow_all

    puts "\n#{[name, yield, input].compact.join(" ")}"
    print "Allow? (y)es / (n)o / (a)ll: "

    case $stdin.gets.to_s.strip.downcase
    when "y" then nil
    when "a"
      @allow_all = true
      nil
    else
      print "Why not? "
      "The user said no. Reason: #{$stdin.gets.to_s.strip}. Adjust, and don't ask for this again."
    end
  end
end

# Never asks. Used by auto mode and test mode.
class AlwaysYes
  def reset = nil
  def refusal(*) = nil
end
