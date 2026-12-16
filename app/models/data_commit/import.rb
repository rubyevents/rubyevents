require "zlib"

# Copies the commits of a gzipped changes file that aren't in the database yet. Every commit is saved on its own, so an
# import that stopped halfway continues with the next one.
#
class DataCommit::Import
  BATCH_SIZE = 500

  def initialize(io)
    @io = io
  end

  def run
    started_at = Time.current
    history_until = DataCommit.minimum(:created_at) || started_at
    known = DataCommit.pluck(:sha).to_set
    imported = 0

    file = Zlib::GzipReader.new(StringIO.new(@io.read), external_encoding: Encoding::UTF_8)
    header = JSON.parse(file.gets.to_s)

    unless header["version"] == Yerba::Record::Changes::VERSION
      raise ArgumentError, "Expected changes with version #{Yerba::Record::Changes::VERSION}, got #{header["version"].inspect}"
    end

    file.each_line do |line|
      entry = JSON.parse(line)
      next if known.include?(entry["sha"])

      committed_at = Time.zone.parse(entry["date"])
      import_commit(entry, committed_at: committed_at, live_at: (started_at if committed_at > history_until))
      imported += 1
    end

    imported
  end

  private

  def import_commit(entry, committed_at:, live_at:)
    DataCommit.transaction do
      commit = DataCommit.create!(sha: entry["sha"], author: entry["author"], subject: entry["subject"], committed_at: committed_at, live_at: live_at)

      follow_renames(entry["changes"])

      rows = entry["changes"].map do |record_type, key, action, field, from, to|
        {data_commit_id: commit.id, record_type: record_type, record_key: key, current_key: key, action: action, field: field, previous_value: from, new_value: to}
      end

      rows.each_slice(BATCH_SIZE) { |batch| DataChange.insert_all!(batch) }
    end
  end

  def follow_renames(changes)
    renames = changes.select { |_record_type, _key, action| action == "renamed" }
      .uniq { |record_type, _key, _action, _field, from| [record_type, from] }
      .map { |record_type, key, _action, _field, from| [key, DataChange.where(record_type: record_type, current_key: from).ids] }

    renames.each { |key, ids| DataChange.where(id: ids).update_all(current_key: key) }
  end
end
