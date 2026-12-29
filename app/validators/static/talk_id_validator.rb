# frozen_string_literal: true

module Static
  # Talk ids are built from the speakers, kind and event (see Talk::StaticID). Talks of a file that would share an id
  # get their title added, and a number when the titles are the same too. The number itself can be any, so talks can be
  # reordered without renaming them.
  #
  class TalkIdValidator < ActiveModel::Validator
    include GitBaseline

    def validate(talk)
      return if talk.file_path.blank?

      expected = expected_id(talk)
      return unless expected

      talk.errors.add(:id, %("\e[31m#{talk["id"]}\e[0m" does not match the expected id "\e[32m#{expected}\e[0m". Run `bin/rails validate:fix` to rename it, rename any thumbnails, and keep the current id as old_id if needed.))
    end

    def fix(talk)
      expected = expected_id(talk)
      return 0 unless expected

      current = talk["id"].to_s
      watchable = talk["video_provider"].in?(::Talk::WATCHABLE_PROVIDERS)

      # Production is seeded from the baseline, so a committed id is the one it knows the talk by
      talk["old_id"] = current if baseline_ids(talk).include?(current) || self.class.baseline_talk_ids.include?(current)
      talk.delete("old_id") if talk["old_id"] == expected
      talk["video_id"] = expected if talk["video_id"] == current && !watchable
      talk["id"] = expected

      move_cued_thumbnail(talk, current, expected) if watchable && talk["start_cue"].present?

      1
    end

    private

    def expected_id(talk)
      expected = expected_ids(talk)[[talk.selector, talk["id"].to_s]]

      expected unless expected.nil? || matches?(talk["id"].to_s, expected, event_slug(talk))
    end

    def matches?(id, expected, event_slug)
      return true if id == expected

      suffix = /(-\d+)?-#{Regexp.escape(event_slug)}\z/
      pattern = Regexp.escape(expected.sub(suffix, ""))
      number = expected[suffix, 1] ? "-\\d+" : ""

      id.match?(/\A#{pattern}#{number}-#{Regexp.escape(event_slug)}\z/)
    end

    # [selector, id] => expected id, for every talk of the file
    def expected_ids(talk)
      Yerba::Record::Validations.cached(self.class, talk.file_path, :expected_ids) do
        FileIds.new(talk.file_records.to_a, event_slug(talk)).expected.transform_keys { |node| [node.selector, node["id"].to_s] }
      end
    end

    def baseline_ids(talk)
      Yerba::Record::Validations.cached(self.class, talk.file_path, :baseline_ids) do
        document = self.class.baseline_file(talk.project_file_path)
        document ? Static::Talk.in_file(talk.project_file_path, document: document).ids : []
      end
    end

    def move_cued_thumbnail(talk, current, expected)
      directory = File.join(talk.path_root.to_s, "app/assets/images/thumbnails", event_slug(talk))
      source = File.join(directory, "#{current}.webp")
      target = File.join(directory, "#{expected}.webp")

      talk.move_file_on_save(source, target)
    end

    def event_slug(talk)
      File.basename(File.dirname(File.expand_path(talk.file_path.to_s)))
    end

    class FileIds
      def initialize(talks, event_slug)
        @talks = talks
        @event_slug = event_slug
      end

      def expected
        ids = @talks.to_h { |talk| [talk, ::Talk::StaticID.generate(event_slug: @event_slug, title: talk["title"], speakers: talk["speakers"], kind: talk["kind"])] }

        add_titles(ids)
        add_numbers(ids)

        ids
      end

      private

      def add_titles(ids)
        duplicates(ids).each do |id, talks|
          talks.each do |talk|
            title = title_without_kind(talk)

            ids[talk] = extend_id(id, title) unless id.include?(title)
          end
        end
      end

      def add_numbers(ids)
        duplicates(ids).each do |id, talks|
          talks.each.with_index(1) { |talk, number| ids[talk] = extend_id(id, number) }
        end
      end

      def duplicates(ids)
        ids.keys.group_by { |talk| ids[talk] }.select { |_id, talks| talks.many? }
      end

      def extend_id(id, part)
        id.sub(/-#{Regexp.escape(@event_slug)}\z/, "-#{part}-#{@event_slug}")
      end

      def title_without_kind(talk)
        title = talk["title"].to_s.parameterize
        kind = talk["kind"].to_s.dasherize

        return title if kind.blank?
        return "" if title == kind

        title.delete_prefix("#{kind}-")
      end
    end
  end
end
