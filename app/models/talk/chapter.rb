# == Schema Information
#
# Table name: talk_chapters
# Database name: primary
#
#  id            :integer          not null, primary key
#  source        :string           default("ai"), not null
#  start_seconds :integer          not null, uniquely indexed => [talk_id]
#  title         :string           not null
#  created_at    :datetime         not null
#  updated_at    :datetime         not null
#  talk_id       :integer          not null, indexed, uniquely indexed => [start_seconds]
#
# Indexes
#
#  index_talk_chapters_on_talk_id                    (talk_id)
#  index_talk_chapters_on_talk_id_and_start_seconds  (talk_id,start_seconds) UNIQUE
#
# Foreign Keys
#
#  talk_id  (talk_id => talks.id)
#
class Talk::Chapter < ApplicationRecord
  MINIMUM_COUNT = 3
  MINIMUM_LENGTH = 10
  TITLE_LENGTH = 80

  belongs_to :talk, touch: true

  enum :source, %w[description ai].index_by(&:itself)

  validates :title, presence: true
  validates :start_seconds, presence: true, numericality: {greater_than_or_equal_to: 0, only_integer: true}

  # Normalizes a list of `{start_seconds:, title:}` hashes into a usable chapter list,
  # or returns an empty list when the entries can't form chapters.
  #
  def self.normalize(entries, duration: nil)
    chapters = entries.filter_map do |entry|
      start_seconds = Integer(entry[:start_seconds] || entry["start_seconds"], exception: false)
      title = (entry[:title] || entry["title"]).to_s.squish.truncate(TITLE_LENGTH)

      next if start_seconds.nil? || start_seconds.negative? || title.blank?
      next if duration.to_i.positive? && start_seconds >= duration

      {start_seconds: start_seconds, title: title}
    end

    chapters = chapters.sort_by { |chapter| chapter[:start_seconds] }.uniq { |chapter| chapter[:start_seconds] }
    chapters = chapters.each_with_object([]) do |chapter, kept|
      kept << chapter if kept.empty? || chapter[:start_seconds] - kept.last[:start_seconds] >= MINIMUM_LENGTH
    end

    return [] if chapters.size < MINIMUM_COUNT
    return [] unless chapters.first[:start_seconds].zero?

    chapters
  end

  def self.replace_for!(talk, entries, source:)
    chapters = normalize(entries, duration: talk.duration_in_seconds)

    transaction do
      talk.chapters.delete_all
      chapters.each { |chapter| talk.chapters.create!(chapter.merge(source: source)) }
    end

    talk.chapters.reload
  end
end
