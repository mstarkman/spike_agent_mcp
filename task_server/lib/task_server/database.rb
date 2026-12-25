require "sequel"

Sequel.extension :migration

class TaskServer::Database
  class << self
    def db
      new.db
    end

    def test_db
      new.test_db
    end
  end

  def db
    @db ||= Sequel.sqlite(File.expand_path("../../db/data/tasks.db", __dir__))
  end

  def test_db
    @test_db ||= begin
      db = Sequel.sqlite # in memory database
      migrations = File.expand_path("../../db/migrations", __dir__)
      Sequel::Migrator.run(db, migrations)
      db
    end
  end
end
