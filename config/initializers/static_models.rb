Rails.autoloaders.main.on_load("Yerba::Record") do |record|
  record.models_loader = -> { Rails.autoloaders.main.eager_load_namespace(Static) }
end

Rails.autoloaders.main.on_load("Yerba::Record::Base") { |base| base.root = Rails.root }
Rails.autoloaders.main.on_load("Yerba::Record::FileRecord") { |file_record| file_record.root = Rails.root }

Rails.autoloaders.main.on_load("Yerba::Record::Changes") do |changes|
  changes.path = Rails.root.join("tmp/data_changes.jsonl").to_s unless Rails.env.test?
end
