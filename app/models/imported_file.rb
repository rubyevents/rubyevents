# frozen_string_literal: true

# == Schema Information
#
# Table name: imported_files
# Database name: primary
#
#  id          :integer          not null, primary key
#  file_path   :string           not null, uniquely indexed
#  fingerprint :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
# Indexes
#
#  index_imported_files_on_file_path  (file_path) UNIQUE
#
require "digest"

class ImportedFile < ApplicationRecord
  def self.digest(path)
    absolute = absolute_path(path)
    return nil unless File.exist?(absolute)

    Digest::MD5.file(absolute).hexdigest
  end

  def self.changed?(path)
    stored = find_by(file_path: relative_path(path))&.fingerprint

    stored != digest(path)
  end

  def self.record!(path, fingerprint: digest(path))
    return if fingerprint.nil?

    upsert(
      {file_path: relative_path(path), fingerprint: fingerprint, created_at: Time.current, updated_at: Time.current},
      unique_by: :file_path
    )
  end

  def self.forget!(path)
    where(file_path: relative_path(path)).delete_all
  end

  def self.missing_paths
    pluck(:file_path).reject { |path| File.exist?(absolute_path(path)) }
  end

  def self.relative_path(path)
    pathname = Pathname.new(path.to_s)
    return pathname.to_s unless pathname.absolute?

    real_root = "#{Rails.root.realpath}/"
    return pathname.to_s.delete_prefix(real_root) if pathname.to_s.start_with?(real_root)

    pathname.relative_path_from(Rails.root).to_s
  end

  def self.absolute_path(path)
    pathname = Pathname.new(path.to_s)

    pathname.absolute? ? pathname.to_s : Rails.root.join(pathname).to_s
  end
end
