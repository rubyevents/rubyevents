Rails.configuration.to_prepare do
  Yerba::Record::Base.root = Rails.root
  Yerba::Record::FileRecord.root = Rails.root
  Yerba::Record::Changes.path = Rails.root.join("tmp/data_changes.jsonl").to_s unless Rails.env.test?

  Rails.autoloaders.main.eager_load_namespace(Static)
end
