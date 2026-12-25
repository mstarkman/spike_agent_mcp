module TaskServer
end

Dir[File.join(__dir__, "task_server", "**", "*.rb")].sort.each { |file| require file }
