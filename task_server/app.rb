require "roda"

class App < Roda
  plugin :common_logger

  route do |r|
    r.root do
      "Task server is running"
    end

    r.get("hello", String) do |name|
      "Hello, #{name}!"
    end
  end
end
