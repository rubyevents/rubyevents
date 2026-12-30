# frozen_string_literal: true

require "test_helper"
require "minitest/mock"

module Static
  class DataImporterTest < ActiveSupport::TestCase
    setup { Static::DataImporter.instance_variable_set(:@talk_ids_in_data, nil) }
    teardown { Static::DataImporter.instance_variable_set(:@talk_ids_in_data, nil) }

    test "routes speakers.yml to Static::Speaker.import_all! and reports success even when it returns nil" do
      called = false
      Static::Speaker.stub(:import_all!, -> { called = true and nil }) do
        assert Static::DataImporter.import("data/speakers.yml")
      end
      assert called
    end

    test "routes topics.yml to Static::Topic.import_all!" do
      called = false
      Static::Topic.stub(:import_all!, -> { called = true }) do
        assert Static::DataImporter.import("data/topics.yml")
      end
      assert called
    end

    test "routes featured_cities.yml to Static::City.import_all!" do
      called = false
      Static::City.stub(:import_all!, -> { called = true }) do
        assert Static::DataImporter.import("data/featured_cities.yml")
      end
      assert called
    end

    test "routes series.yml to EventSeries#import_series! and re-imports the events of the series and its children" do
      calls = []
      fake_event = Struct.new(:slug) do
        define_method(:import_event!) { calls << slug }
      end
      fake_series = Struct.new(:events, :children) do
        define_method(:import_series!) { calls << :series }
      end

      child = fake_series.new([fake_event.new("child-2024")], [])
      series = fake_series.new([fake_event.new("parent-2024")], [child])

      Static::DataImporter.stub(:series_for, series) do
        assert Static::DataImporter.import("data/rubyconf/series.yml")
      end

      assert_equal [:series, "parent-2024", "child-2024"], calls
    end

    test "model_for applies the sibling-file rules for series-level and event-level files" do
      series_involvements = Rails.root.join("data/amsterdam-rb/involvements.yml").to_s
      event_involvements = Rails.root.join("data/rubyconf/rubyconf-2024/involvements.yml").to_s
      nested_series = Rails.root.join("data/rails-girls/rails-girls-bern/series.yml").to_s

      assert_equal Static::SeriesInvolvement, Static::DataImporter.model_for(series_involvements)
      assert_equal Static::Involvement, Static::DataImporter.model_for(event_involvements)
      assert_equal Static::EventSeries, Static::DataImporter.model_for(nested_series)
    end

    test "routes series-level files to the series' import methods" do
      {
        "involvements" => :import_involvements!,
        "sponsors" => :import_sponsors!,
        "cfp" => :import_cfps!
      }.each do |basename, method|
        File.write(Rails.root.join("data/amsterdam-rb/#{basename}.yml"), "--- []\n") unless File.exist?(Rails.root.join("data/amsterdam-rb/#{basename}.yml"))

        record = Object.new
        static_series = Minitest::Mock.new
        static_series.expect(:event_series_record, record)
        static_series.expect(method, true, [record])

        Static::DataImporter.stub(:series_for, static_series) do
          assert Static::DataImporter.import("data/amsterdam-rb/#{basename}.yml")
        end

        static_series.verify
      end
    ensure
      %w[sponsors cfp].each do |basename|
        path = Rails.root.join("data/amsterdam-rb/#{basename}.yml")
        File.delete(path) if File.exist?(path) && File.read(path) == "--- []\n"
      end
    end

    test "routes event.yml and venue.yml to Event#import_event! and applies removed_talk_ids" do
      %w[event venue].each do |basename|
        record = Object.new
        static_event = Minitest::Mock.new
        static_event.expect(:import_event!, record)
        static_event.expect(:destroy_removed_talks!, nil, [record])

        Static::DataImporter.stub(:event_for, static_event) do
          assert Static::DataImporter.import("data/rubyconf/rubyconf-2024/#{basename}.yml")
        end

        static_event.verify
      end
    end

    test "routes per-event child files through with_event" do
      {
        "videos" => :import_videos!,
        "sponsors" => :import_sponsors!,
        "cfp" => :import_cfps!,
        "involvements" => :import_involvements!
      }.each do |basename, method|
        record = Struct.new(:talks).new(nil)
        static_event = Minitest::Mock.new
        static_event.expect(:slug, "rubyconf-2024")
        static_event.expect(method, true, [record])

        Static::DataImporter.stub(:event_for, static_event) do
          Static::DataImporter.stub(:destroy_talks_not_in_data!, nil) do
            ::Event.stub(:find_by, record) do
              assert Static::DataImporter.import("data/rubyconf/rubyconf-2024/#{basename}.yml")
            end
          end
        end

        static_event.verify
      end
    end

    test "importing a child file auto-imports the event when it is not in the database yet" do
      record = Struct.new(:talks).new(nil)
      static_event = Minitest::Mock.new
      static_event.expect(:slug, "rubyconf-2024")
      static_event.expect(:import_event!, record)
      static_event.expect(:import_videos!, true, [record])

      Static::DataImporter.stub(:event_for, static_event) do
        Static::DataImporter.stub(:destroy_talks_not_in_data!, nil) do
          ::Event.stub(:find_by, nil) do
            assert Static::DataImporter.import("data/rubyconf/rubyconf-2024/videos.yml")
          end
        end
      end

      static_event.verify
    end

    test "returns false when the event is unknown in the data files" do
      Static::DataImporter.stub(:event_for, nil) do
        assert_equal false, Static::DataImporter.import("data/unknown/unknown-2024/videos.yml")
      end
    end

    test "schedule files are handled as a no-op" do
      assert_equal true, Static::DataImporter.import("data/rubyconf/rubyconf-2024/schedule.yml")
    end

    test "unknown data paths return false" do
      assert_equal false, Static::DataImporter.import("data/rubyconf/rubyconf-2024/unknown.yml")
    end

    test "import accepts absolute paths" do
      called = false
      Static::Speaker.stub(:import_all!, -> { called = true }) do
        Static::DataImporter.import(Rails.root.join("data/speakers.yml").to_s)
      end
      assert called
    end

    test "seed_changed! imports changed files once and skips unchanged ones" do
      relative = "tmp/data_importer_seed_changed_test.yml"
      absolute = Rails.root.join(relative)
      File.write(absolute, "one\n")

      imported = []
      Static::DataImporter.stub(:seed_phases, [[absolute.to_s]]) do
        Static::DataImporter.stub(:import, ->(path, reload: false) {
          imported << path
          true
        }) do
          first = Static::DataImporter.seed_changed!(logger: ->(_) {})
          assert_equal 1, first[:imported]
          assert_equal 0, first[:skipped]

          second = Static::DataImporter.seed_changed!(logger: ->(_) {})
          assert_equal 0, second[:imported]
          assert_equal 1, second[:skipped]
        end
      end

      assert_equal [relative], imported
    ensure
      File.delete(absolute) if File.exist?(absolute)
      ImportedFile.forget!(relative)
    end

    test "seed_changed! logs how long each file took, with its queries and transactions" do
      relative = "tmp/data_importer_seed_timings_test.yml"
      absolute = Rails.root.join(relative)
      File.write(absolute, "one\n")

      lines = []
      Static::DataImporter.stub(:seed_phases, [[absolute.to_s]]) do
        Static::DataImporter.stub(:import, ->(_path) {
          ActiveSupport::Notifications.publish("sql.active_record", 1.0, 1.25, "id", {name: "User Load"})
          ActiveSupport::Notifications.publish("sql.active_record", 2.0, 2.5, "id", {name: "User Update"})
          ActiveSupport::Notifications.publish("sql.active_record", 3.0, 5.0, "id", {name: "TRANSACTION"})
          true
        }) do
          Static::DataImporter.seed_changed!(logger: ->(line) { lines << line })
        end
      end

      assert_match(/\Aimported #{Regexp.escape(relative)} in \d+\.\d{2}s \(2 queries in 0\.75s, transactions in 2\.00s\)\z/, lines.first)
    ensure
      File.delete(absolute) if File.exist?(absolute)
      ImportedFile.forget!(relative)
    end

    test "seed_changed! reports files the importer cannot route as failed" do
      relative = "tmp/data_importer_seed_unrouted_test.yml"
      absolute = Rails.root.join(relative)
      File.write(absolute, "one\n")

      Static::DataImporter.stub(:seed_phases, [[absolute.to_s]]) do
        Static::DataImporter.stub(:import, ->(_path) { false }) do
          result = Static::DataImporter.seed_changed!(logger: ->(_) {})

          assert_equal [relative], result[:failed]
        end
      end

      assert ImportedFile.changed?(relative)
    ensure
      File.delete(absolute) if File.exist?(absolute)
      ImportedFile.forget!(relative)
    end

    test "seed_changed! reports failed files and retries them on the next run" do
      relative = "tmp/data_importer_seed_failed_test.yml"
      absolute = Rails.root.join(relative)
      File.write(absolute, "one\n")

      Static::DataImporter.stub(:seed_phases, [[absolute.to_s]]) do
        Static::DataImporter.stub(:import, ->(_path, reload: false) { raise "boom" }) do
          first = Static::DataImporter.seed_changed!(logger: ->(_) {})
          assert_equal [relative], first[:failed]
          assert_equal 0, first[:imported]

          second = Static::DataImporter.seed_changed!(logger: ->(_) {})
          assert_equal [relative], second[:failed]
        end
      end

      assert ImportedFile.changed?(relative)
    ensure
      File.delete(absolute) if File.exist?(absolute)
      ImportedFile.forget!(relative)
    end

    test "seed_changed! removes deleted data files and forgets their fingerprints" do
      relative = "data/rubyconf/rubyconf-2099/sponsors.yml"
      ImportedFile.create!(file_path: relative, fingerprint: "stale")
      removed = []

      Static::DataImporter.stub(:seed_phases, []) do
        Static::DataImporter.stub(:remove, ->(path, reload: true) { removed << path }) do
          result = Static::DataImporter.seed_changed!(logger: ->(_) {})

          assert_equal 1, result[:removed]
        end
      end

      assert_equal [relative], removed
      assert_not ImportedFile.exists?(file_path: relative)
    end

    test "seed_changed! keeps the fingerprint of a deleted file when removing it fails" do
      relative = "data/rubyconf/rubyconf-2099/sponsors.yml"
      ImportedFile.create!(file_path: relative, fingerprint: "stale")

      Static::DataImporter.stub(:seed_phases, []) do
        Static::DataImporter.stub(:remove, ->(_path, reload: true) { raise "boom" }) do
          result = Static::DataImporter.seed_changed!(logger: ->(_) {})

          assert_equal [relative], result[:failed]
        end
      end

      assert ImportedFile.exists?(file_path: relative)
    ensure
      ImportedFile.forget!(relative)
    end

    test "remove destroys the records of a deleted per-event file" do
      {
        "sponsors" => :sponsors,
        "cfp" => :cfps,
        "involvements" => :event_involvements
      }.each do |basename, association|
        records = Minitest::Mock.new
        records.expect(:destroy_all, [])
        event = Minitest::Mock.new
        event.expect(:public_send, records, [association])

        Static::Event.stub(:find_by_slug, nil) do
          ::Event.stub(:find_by, event) do
            assert Static::DataImporter.remove("data/rubyconf/rubyconf-2024/#{basename}.yml")
          end
        end

        records.verify
        event.verify
      end
    end

    test "remove keeps the records of a per-event file whose event moved to another folder" do
      moved = Struct.new(:file_path).new(Rails.root.join("data/rubyconf/rubyconf-2024/event.yml").to_s)

      Static::Event.stub(:find_by_slug, moved) do
        ::Event.stub(:find_by, ->(*) { flunk "should not touch the moved event" }) do
          assert_equal false, Static::DataImporter.remove("data/old-folder/rubyconf-2024/videos.yml")
          assert_equal false, Static::DataImporter.remove("data/old-folder/rubyconf-2024/sponsors.yml")
        end
      end
    end

    test "remove re-imports the event when its venue.yml is deleted" do
      static_event = Minitest::Mock.new
      static_event.expect(:import_event!, Object.new)

      Static::Event.stub(:find_by_slug, static_event) do
        assert Static::DataImporter.remove("data/rubyconf/rubyconf-2024/venue.yml")
      end

      static_event.verify
    end

    test "remove destroys the talks of a deleted videos.yml that are no longer in the data" do
      event = ::Event.create!(name: "Gone 2099", slug: "gone-2099", series: ::EventSeries.create!(name: "Gone", slug: "gone"))
      kept = ::Talk.create!(title: "Moved", static_id: "moved-talk", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "moved-talk")
      ::Talk.create!(title: "Gone", static_id: "gone-talk", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "gone-talk")

      Static::Talk.stub(:ids, ["moved-talk"]) do
        assert Static::DataImporter.remove("data/gone/gone-2099/videos.yml")
      end

      assert_equal [kept], event.talks.reload.to_a
    end

    test "remove keeps the talks of a deleted videos.yml that a new event still migrates through old_talk_ids" do
      event = ::Event.create!(name: "Gone 2099", slug: "gone-2099", series: ::EventSeries.create!(name: "Gone", slug: "gone"))
      migrating = ::Talk.create!(title: "Gone Meetup", static_id: "gone-meetup", event: event, date: "2099-01-01", video_provider: "children", video_id: "gone-meetup")
      splitting = Struct.new(:old_talk_ids).new(["gone-meetup"])

      Static::Talk.stub(:ids, []) do
        Static::Event.stub(:all, [splitting]) do
          Static::Event.stub(:find_by_slug, nil) do
            assert Static::DataImporter.remove("data/gone/gone-2099/videos.yml")
          end
        end
      end

      assert_equal [migrating], event.talks.reload.to_a
    end

    test "remove destroys a deleted event that is no longer in the data" do
      event = ::Event.create!(name: "Gone 2099", slug: "gone-2099", series: ::EventSeries.create!(name: "Gone", slug: "gone"))
      ::EventParticipation.create!(user: users(:one), event: event, role: "speaker")

      assert Static::DataImporter.remove("data/gone/gone-2099/event.yml")
      assert_not ::Event.exists?(event.id)
    end

    test "remove refuses to destroy a deleted event that still has attendees" do
      event = ::Event.create!(name: "Gone 2099", slug: "gone-2099", series: ::EventSeries.create!(name: "Gone", slug: "gone"))
      ::EventParticipation.create!(user: users(:one), event: event, role: "attendee")

      assert_raises(Static::ImportError) { Static::DataImporter.remove("data/gone/gone-2099/event.yml") }
      assert ::Event.exists?(event.id)
    end

    def static_event(attributes, path)
      Static::Event.new(document: Yerba::Document.from(attributes, path: Rails.root.join(path).to_s))
    end

    test "remove merges a deleted event into the event that lists it in its old_ids" do
      series = ::EventSeries.create!(name: "Kept", slug: "kept")
      kept = ::Event.create!(name: "Kept 2099", slug: "kept-2099", series: series)
      gone = ::Event.create!(name: "Gone 2099", slug: "gone-2099", series: series)
      ::EventParticipation.create!(user: users(:one), event: gone, role: "attendee")
      gone.slug_aliases.create!(name: "gone-99", slug: "gone-99")
      pointing = ::Event.create!(name: "Pointing 2099", slug: "pointing-2099", series: series, canonical: gone)
      claimant = static_event({"id" => "kept-2099", "old_ids" => ["gone-2099"]}, "data/kept/kept-2099/event.yml")

      Static::Talk.stub(:ids, []) do
        Static::Event.stub(:find_by_slug, nil) do
          Static::Event.stub(:all, [claimant]) do
            assert Static::DataImporter.remove("data/kept/gone-2099/event.yml")
          end
        end
      end

      assert_not ::Event.exists?(gone.id)
      assert_equal "attendee", ::EventParticipation.find_by(user: users(:one), event: kept)&.role
      assert_equal kept, ::Alias.find_by(slug: "gone-2099")&.aliasable
      assert_equal kept, ::Alias.find_by(slug: "gone-99")&.aliasable
      assert_equal kept.id, pointing.reload.canonical_id
    end

    test "remove refuses to drop a deleted event listed in old_ids while it still has talks in the data" do
      series = ::EventSeries.create!(name: "Kept", slug: "kept")
      ::Event.create!(name: "Kept 2099", slug: "kept-2099", series: series)
      gone = ::Event.create!(name: "Gone 2099", slug: "gone-2099", series: series)
      ::Talk.create!(title: "Still here", static_id: "still-here", event: gone, date: "2099-01-01", video_provider: "not_recorded", video_id: "still-here")
      claimant = static_event({"id" => "kept-2099", "old_ids" => ["gone-2099"]}, "data/kept/kept-2099/event.yml")

      Static::Talk.stub(:ids, ["still-here"]) do
        Static::Event.stub(:find_by_slug, nil) do
          Static::Event.stub(:all, [claimant]) do
            assert_raises(Static::ImportError) { Static::DataImporter.remove("data/kept/gone-2099/event.yml") }
          end
        end
      end

      assert ::Event.exists?(gone.id)
    end

    test "remove clears canonical references before destroying a deleted event" do
      series = ::EventSeries.create!(name: "Gone", slug: "gone")
      gone = ::Event.create!(name: "Gone 2099", slug: "gone-2099", series: series)
      other = ::Event.create!(name: "Other 2099", slug: "other-2099", series: series, canonical: gone)

      Static::Talk.stub(:ids, []) do
        Static::Event.stub(:find_by_slug, nil) do
          Static::Event.stub(:all, []) do
            assert Static::DataImporter.remove("data/gone/gone-2099/event.yml")
          end
        end
      end

      assert_not ::Event.exists?(gone.id)
      assert_nil other.reload.canonical_id
    end

    test "remove moves the followers and aliases of a deleted series to the series that lists it in its old_ids" do
      gone = ::EventSeries.create!(name: "Gone", slug: "gone")
      kept = ::EventSeries.create!(name: "Kept", slug: "kept")
      ::Subscription.create!(user: users(:one), subscribable: gone)
      ::Subscription.create!(user: users(:two), subscribable: gone)
      ::Subscription.create!(user: users(:two), subscribable: kept)
      gone.aliases.create!(name: "gone-conf", slug: "gone-conf")
      claimant = Struct.new(:old_ids, :event_series_record).new(["gone"], kept)

      Static::EventSeries.stub(:find_by_slug, nil) do
        Static::EventSeries.stub(:all, [claimant]) do
          assert Static::DataImporter.remove("data/gone/series.yml")
        end
      end

      assert_not ::EventSeries.exists?(gone.id)
      assert kept.subscriptions.exists?(user: users(:one))
      assert_equal 1, kept.subscriptions.where(user: users(:two)).count
      assert_equal kept, ::Alias.find_by(slug: "gone-conf")&.aliasable
    end

    test "remove refuses to delete watched talks of a deleted videos.yml unless they are in removed_talk_ids" do
      event = ::Event.create!(name: "Gone 2099", slug: "gone-2099", series: ::EventSeries.create!(name: "Gone", slug: "gone"))
      talk = ::Talk.create!(title: "Watched", static_id: "watched-talk", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "watched-talk")
      ::WatchedTalk.create!(user: users(:one), talk: talk, progress_seconds: 10)
      removing = static_event({"id" => "gone-2099", "removed_talk_ids" => ["watched-talk"]}, "data/gone/gone-2099/event.yml")

      Static::Talk.stub(:ids, []) do
        Static::Event.stub(:find_by_slug, nil) do
          Static::Event.stub(:all, []) do
            assert_raises(Static::ImportError) { Static::DataImporter.remove("data/gone/gone-2099/videos.yml") }
          end

          assert ::Talk.exists?(talk.id)

          Static::Event.stub(:all, [removing]) do
            assert Static::DataImporter.remove("data/gone/gone-2099/videos.yml")
          end
        end
      end

      assert_not ::Talk.exists?(talk.id)
    end

    test "importing a videos.yml prunes the event's talks that are no longer in the data" do
      record = Struct.new(:talks).new(:talks_relation)
      static_event = Minitest::Mock.new
      static_event.expect(:slug, "rubyconf-2024")
      static_event.expect(:import_videos!, true, [record])
      pruned = []

      Static::DataImporter.stub(:event_for, static_event) do
        Static::DataImporter.stub(:destroy_talks_not_in_data!, ->(talks, reason:) { pruned << [talks, reason] }) do
          ::Event.stub(:find_by, record) do
            assert Static::DataImporter.import("data/rubyconf/rubyconf-2024/videos.yml")
          end
        end
      end

      static_event.verify
      assert_equal [[:talks_relation, "Importing data/rubyconf/rubyconf-2024/videos.yml"]], pruned
    end

    test "destroy_talks_not_in_data! destroys only the talks missing from every data file" do
      event = ::Event.create!(name: "Kept 2099", slug: "kept-2099", series: ::EventSeries.create!(name: "Kept", slug: "kept"))
      kept = ::Talk.create!(title: "Kept", static_id: "kept-talk", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "kept-talk")
      ::Talk.create!(title: "Gone", static_id: "gone-talk", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "gone-talk")

      Static::Talk.stub(:ids, ["kept-talk"]) do
        Static::Event.stub(:all, []) do
          Static::DataImporter.destroy_talks_not_in_data!(event.talks, reason: "Importing data/kept/kept-2099/videos.yml")
        end
      end

      assert_equal [kept], event.talks.reload.to_a
    end

    test "destroy_talks_not_in_data! keeps child talks that are still in the data when destroying their parent" do
      series = ::EventSeries.create!(name: "Kept", slug: "kept")
      event = ::Event.create!(name: "Kept 2099", slug: "kept-2099", series: series)
      other = ::Event.create!(name: "Other 2099", slug: "other-2099", series: series)
      parent = ::Talk.create!(title: "Lightning Talks", static_id: "lightning-talks", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "lightning-talks")
      child = ::Talk.create!(title: "Moved", static_id: "moved-child", event: other, parent_talk: parent, date: "2099-01-01", video_provider: "not_recorded", video_id: "moved-child")
      ::WatchedTalk.create!(user: users(:one), talk: child, progress_seconds: 10)

      Static::Talk.stub(:ids, ["moved-child"]) do
        Static::Event.stub(:all, []) do
          Static::DataImporter.destroy_talks_not_in_data!(event.talks, reason: "Importing data/kept/kept-2099/videos.yml")
        end
      end

      assert_not ::Talk.exists?(parent.id)
      assert_nil child.reload.parent_talk_id
      assert child.watched_talks.exists?
    end

    test "destroy_talks_not_in_data! refuses to cascade into watched child talks of another event that are gone from the data" do
      series = ::EventSeries.create!(name: "Kept", slug: "kept")
      event = ::Event.create!(name: "Kept 2099", slug: "kept-2099", series: series)
      other = ::Event.create!(name: "Other 2099", slug: "other-2099", series: series)
      parent = ::Talk.create!(title: "Lightning Talks", static_id: "lightning-talks", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "lightning-talks")
      child = ::Talk.create!(title: "Gone", static_id: "gone-child", event: other, parent_talk: parent, date: "2099-01-01", video_provider: "not_recorded", video_id: "gone-child")
      ::WatchedTalk.create!(user: users(:one), talk: child, progress_seconds: 10)

      error = Static::Talk.stub(:ids, []) do
        Static::Event.stub(:all, []) do
          assert_raises(Static::ImportError) { Static::DataImporter.destroy_talks_not_in_data!(event.talks, reason: "Importing data/kept/kept-2099/videos.yml") }
        end
      end

      assert_includes error.message, "gone-child"
      assert ::Talk.exists?(parent.id)
      assert ::Talk.exists?(child.id)
    end

    test "destroy_talks_not_in_data! keeps grandchild talks that are still in the data when destroying their ancestors" do
      series = ::EventSeries.create!(name: "Kept", slug: "kept")
      event = ::Event.create!(name: "Kept 2099", slug: "kept-2099", series: series)
      other = ::Event.create!(name: "Other 2099", slug: "other-2099", series: series)
      parent = ::Talk.create!(title: "Lightning Talks", static_id: "lightning-talks", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "lightning-talks")
      child = ::Talk.create!(title: "Gone", static_id: "gone-child", event: other, parent_talk: parent, date: "2099-01-01", video_provider: "not_recorded", video_id: "gone-child")
      grandchild = ::Talk.create!(title: "Moved", static_id: "moved-grandchild", event: other, parent_talk: child, date: "2099-01-01", video_provider: "not_recorded", video_id: "moved-grandchild")

      Static::Talk.stub(:ids, ["moved-grandchild"]) do
        Static::Event.stub(:all, []) do
          Static::DataImporter.destroy_talks_not_in_data!(event.talks, reason: "Importing data/kept/kept-2099/videos.yml")
        end
      end

      assert_not ::Talk.exists?(parent.id)
      assert_not ::Talk.exists?(child.id)
      assert_nil grandchild.reload.parent_talk_id
    end

    test "destroy_talks_not_in_data! refuses to cascade into watched grandchild talks that are gone from the data" do
      series = ::EventSeries.create!(name: "Kept", slug: "kept")
      event = ::Event.create!(name: "Kept 2099", slug: "kept-2099", series: series)
      other = ::Event.create!(name: "Other 2099", slug: "other-2099", series: series)
      parent = ::Talk.create!(title: "Lightning Talks", static_id: "lightning-talks", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "lightning-talks")
      child = ::Talk.create!(title: "Gone", static_id: "gone-child", event: other, parent_talk: parent, date: "2099-01-01", video_provider: "not_recorded", video_id: "gone-child")
      grandchild = ::Talk.create!(title: "Gone too", static_id: "gone-grandchild", event: other, parent_talk: child, date: "2099-01-01", video_provider: "not_recorded", video_id: "gone-grandchild")
      ::WatchedTalk.create!(user: users(:one), talk: grandchild, progress_seconds: 10)

      error = Static::Talk.stub(:ids, []) do
        Static::Event.stub(:all, []) do
          assert_raises(Static::ImportError) { Static::DataImporter.destroy_talks_not_in_data!(event.talks, reason: "Importing data/kept/kept-2099/videos.yml") }
        end
      end

      assert_includes error.message, "gone-grandchild"
      assert ::Talk.exists?(grandchild.id)
    end

    test "remove explains that the event claiming a deleted event isn't imported yet, before deleting any of its talks" do
      event = ::Event.create!(name: "Gone 2099", slug: "gone-2099", series: ::EventSeries.create!(name: "Gone", slug: "gone"))
      talk = ::Talk.create!(title: "Gone", static_id: "gone-talk", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "gone-talk")
      claimant = static_event({"id" => "kept-2099", "old_ids" => ["gone-2099"]}, "data/kept/kept-2099/event.yml")

      error = Static::Talk.stub(:ids, []) do
        Static::Event.stub(:find_by_slug, nil) do
          Static::Event.stub(:all, [claimant]) do
            assert_raises(Static::ImportError) { Static::DataImporter.remove("data/kept/gone-2099/event.yml") }
          end
        end
      end

      assert_match(/kept-2099 isn't in the database yet/, error.message)
      assert ::Talk.exists?(talk.id)
    end

    test "destroy_talks_not_in_data! names what would delete the watched talks" do
      event = ::Event.create!(name: "Gone 2099", slug: "gone-2099", series: ::EventSeries.create!(name: "Gone", slug: "gone"))
      talk = ::Talk.create!(title: "Watched", static_id: "watched-talk", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "watched-talk")
      ::WatchedTalk.create!(user: users(:one), talk: talk, progress_seconds: 10)

      error = Static::Talk.stub(:ids, []) do
        Static::Event.stub(:all, []) do
          assert_raises(Static::ImportError) { Static::DataImporter.destroy_talks_not_in_data!(event.talks, reason: "Removing data/gone/gone-2099/event.yml") }
        end
      end

      assert_match(/\ARemoving data\/gone\/gone-2099\/event.yml would delete 1 watched or saved talk /, error.message)
    end

    test "orphans lists events, series and talks that no data file produces or claims" do
      series = ::EventSeries.create!(name: "Orphan", slug: "orphan")
      event = ::Event.create!(name: "Orphan 2099", slug: "orphan-2099", series: series)
      ::Talk.create!(title: "Orphan", static_id: "orphan-talk", event: event, date: "2099-01-01", video_provider: "not_recorded", video_id: "orphan-talk")

      orphans = Static::Talk.stub(:ids, []) do
        Static::Event.stub(:all, []) do
          Static::EventSeries.stub(:all, []) { Static::DataImporter.orphans }
        end
      end

      assert_includes orphans[:events], "orphan-2099"
      assert_includes orphans[:series], "orphan"
      assert_includes orphans[:talks], "orphan-talk"
    end

    test "remove destroys a deleted series without events and refuses one that still has events" do
      empty = ::EventSeries.create!(name: "Gone", slug: "gone")
      busy = ::EventSeries.create!(name: "Busy", slug: "busy")
      ::Event.create!(name: "Busy 2099", slug: "busy-2099", series: busy)

      assert Static::DataImporter.remove("data/gone/series.yml")
      assert_not ::EventSeries.exists?(empty.id)

      assert_raises(Static::ImportError) { Static::DataImporter.remove("data/busy/series.yml") }
      assert ::EventSeries.exists?(busy.id)
    end

    test "remove ignores deleted schedules and global files" do
      %w[rubyconf/rubyconf-2024/schedule.yml speakers.yml].each do |path|
        assert_equal false, Static::DataImporter.remove("data/#{path}")
      end
    end

    test "seed_changed! imports, removes event files, finalizes, then removes events and series" do
      calls = []
      deleted = %w[data/gone/series.yml data/gone/gone-2099/event.yml data/gone/gone-2099/videos.yml]
      deleted.each { |path| ImportedFile.create!(file_path: path, fingerprint: "stale") }
      relative = "tmp/data_importer_seed_order_test.yml"
      File.write(Rails.root.join(relative), "one\n")

      begin
        Static::DataImporter.stub(:seed_phases, [[Rails.root.join(relative).to_s]]) do
          Static::DataImporter.stub(:import, ->(path, reload: false) { calls << [:import, path] }) do
            Static::DataImporter.stub(:remove, ->(path, reload: true) { calls << [:remove, path] }) do
              Static::DataImporter.stub(:finalize!, ->(paths, logger:) { (calls << [:finalize, paths]) && [] }) do
                Static::DataImporter.seed_changed!(logger: ->(_) {})
              end
            end
          end
        end
      ensure
        File.delete(Rails.root.join(relative))
      end

      expected = [
        [:import, relative],
        [:remove, "data/gone/gone-2099/videos.yml"],
        [:finalize, [relative, "data/gone/gone-2099/videos.yml"]],
        [:remove, "data/gone/gone-2099/event.yml"],
        [:remove, "data/gone/series.yml"],
        [:finalize, ["data/gone/gone-2099/event.yml", "data/gone/series.yml"]]
      ]

      assert_equal expected, calls
    end

    test "seed_changed! records the fingerprint the file had before it was imported" do
      relative = "tmp/data_importer_seed_race_test.yml"
      absolute = Rails.root.join(relative)
      File.write(absolute, "one\n")

      Static::DataImporter.stub(:seed_phases, [[absolute.to_s]]) do
        Static::DataImporter.stub(:import, ->(_path, reload: false) { File.write(absolute, "two\n") }) do
          Static::DataImporter.seed_changed!(logger: ->(_) {})
        end
      end

      assert ImportedFile.changed?(relative)
    ensure
      File.delete(absolute) if File.exist?(absolute)
      ImportedFile.forget!(relative)
    end

    test "changes only scans the data files in development" do
      Static::DataImporter.stub(:seed_phases, -> { flunk "should not scan data/ outside development" }) do
        assert_equal [ImportedFile.count, ImportedFile.maximum(:updated_at)&.to_i], Static::DataImporter.state_signature
      end
    end

    test "sync imports only the batch's changed files in one pass without per-file reloads" do
      relative = "tmp/data_importer_sync_batch_test.yml"
      other = "tmp/data_importer_sync_other_test.yml"
      [relative, other].each { |path| File.write(Rails.root.join(path), "one\n") }
      imported = []

      Static::DataImporter.stub(:seed_phases, [[Rails.root.join(other).to_s, Rails.root.join(relative).to_s]]) do
        Static::DataImporter.stub(:import, ->(path, reload: false) {
          imported << [path, reload]
          true
        }) do
          Search::Backend.stub(:reindex_all, -> { flunk "should not reindex everything for a small batch" }) do
            Search::Backend.stub(:reindex_changed_since, ->(_time, counts_before:) {}) do
              Static::DataImporter.sync([relative, relative], logger: ->(_) {})
            end
          end
        end
      end

      assert_equal [[relative, false]], imported
      assert_not ImportedFile.changed?(relative)
      assert ImportedFile.changed?(other)
    ensure
      [relative, other].each do |path|
        File.delete(Rails.root.join(path)) if File.exist?(Rails.root.join(path))
        ImportedFile.forget!(path)
      end
    end

    test "sync removes the batch's deleted files" do
      relative = "data/rubyconf/rubyconf-2099/sponsors.yml"
      other = "data/rubyconf/rubyconf-2099/cfp.yml"
      [relative, other].each { |path| ImportedFile.create!(file_path: path, fingerprint: "stale") }
      removed = []

      Static::DataImporter.stub(:seed_phases, []) do
        Static::DataImporter.stub(:remove, ->(path, reload: true) { removed << [path, reload] }) do
          Static::DataImporter.sync([relative], logger: ->(_) {})
        end
      end

      assert_equal [[relative, false]], removed
      assert_not ImportedFile.exists?(file_path: relative)
      assert ImportedFile.exists?(file_path: other)
    ensure
      ImportedFile.forget!(other)
    end

    test "sync skips per-record indexing and then indexes what changed" do
      indexing_skipped = nil
      reindexed = 0

      Static::DataImporter.stub(:seed_changed!, ->(only:, logger:) {
        indexing_skipped = Search::Backend.skip_indexing
        assert_equal ["data/series-1/series.yml"], only
        {imported: 1, removed: 0, skipped: 0, failed: []}
      }) do
        Search::Backend.stub(:reindex_changed_since, ->(_time, counts_before:) { reindexed += 1 }) do
          Static::DataImporter.sync(["data/series-1/series.yml"], logger: ->(_) {})
        end
      end

      assert indexing_skipped
      assert_equal 1, reindexed
    end

    test "with_indexing_for skips per-record indexing and then indexes what changed since it started" do
      started_at = Time.current
      indexing_skipped = nil
      reindexed_since = nil

      Search::Backend.stub(:reindex_all, -> { flunk "should not reindex everything" }) do
        Search::Backend.stub(:reindex_changed_since, ->(time, counts_before:) { reindexed_since = time }) do
          Static::DataImporter.with_indexing_for do
            indexing_skipped = Search::Backend.skip_indexing
            {imported: 1, removed: 0, skipped: 0, failed: []}
          end
        end
      end

      assert indexing_skipped
      assert_not Search::Backend.skip_indexing
      assert_operator reindexed_since, :>=, started_at
    end

    test "record_speaker_participations only records speakers of talks that changed since the given time" do
      talk = talks(:one)
      since = 1.minute.from_now
      travel_to(2.minutes.from_now) { talk.touch }

      Static::DataImporter.record_speaker_participations(since: since)

      expected = talk.kept_user_talks.map { |user_talk| [user_talk.user_id, talk.event_id] }
      assert expected.any?
      assert_equal expected.sort, EventParticipation.where(role: "speaker").pluck(:user_id, :event_id).sort
    end

    test "record_speaker_participations records every speaker without a time" do
      Static::DataImporter.record_speaker_participations

      expected = UserTalk.kept.joins(talk: :event).pluck(:user_id, "talks.event_id").uniq
      assert_equal expected.sort, EventParticipation.where(role: "speaker").pluck(:user_id, :event_id).sort
    end

    test "with_indexing_for does not reindex when nothing changed" do
      Search::Backend.stub(:reindex_all, -> { flunk "should not reindex" }) do
        Search::Backend.stub(:reindex_changed_since, ->(_time, **) { flunk "should not reindex" }) do
          result = Static::DataImporter.with_indexing_for { {imported: 0, removed: 0, skipped: 5, failed: []} }

          assert_equal 5, result[:skipped]
        end
      end
    end

    test "remove destroys the series' records of a deleted series-level file" do
      records = Minitest::Mock.new
      records.expect(:destroy_all, [])
      event_series = Minitest::Mock.new
      event_series.expect(:public_send, records, [:event_involvements])

      Static::EventSeries.stub(:find_by_slug, nil) do
        ::EventSeries.stub(:find_by, event_series) do
          assert Static::DataImporter.remove("data/amsterdam-rb/involvements.yml")
        end
      end

      records.verify
      event_series.verify
    end

    test "finalize! migrates old talks of touched events and merges old events of their series" do
      calls = []
      fake_series = Struct.new(:slug, :file_path) do
        define_method(:event_series_record) { :series_record }
        define_method(:merge_old_events!) { |record| calls << [:merge, slug, record] }
        define_method(:update_frequency!) { |record| calls << [:frequency, slug, record] }
      end
      fake_event = Struct.new(:slug, :file_path, :series, :old_talk_ids) do
        define_method(:migrate_old_talks!) { |record| calls << [:migrate, slug, record] }
      end

      series = fake_series.new("rug-b", Rails.root.join("data/rug-b/series.yml").to_s)
      event = fake_event.new("rug-b-2012-11-01", Rails.root.join("data/rug-b/rug-b-2012-11-01/event.yml").to_s, series, ["rug-b-old-talk"])
      record = Struct.new(:slug).new("rug-b-2012-11-01")

      Static::DataImporter.stub(:event_for, event) do
        Static::DataImporter.stub(:series_for, series) do
          ::Event.stub(:where, [record]) do
            failed = Static::DataImporter.finalize!(["data/rug-b/rug-b-2012-11-01/videos.yml", "data/rug-b/rug-b-2012-11-01/event.yml"], logger: ->(_) {})

            assert_empty failed
          end
        end
      end

      assert_equal [[:migrate, "rug-b-2012-11-01", record], [:merge, "rug-b", :series_record], [:frequency, "rug-b", :series_record]], calls
    end

    test "finalize! skips the database lookup for events without old_talk_ids" do
      fake_series = Struct.new(:slug, :file_path) do
        define_method(:event_series_record) { :series_record }
        define_method(:merge_old_events!) { |_record| }
        define_method(:update_frequency!) { |_record| }
      end
      fake_event = Struct.new(:slug, :file_path, :series, :old_talk_ids) do
        define_method(:migrate_old_talks!) { |_record| flunk "should not migrate" }
      end

      series = fake_series.new("rug-b", Rails.root.join("data/rug-b/series.yml").to_s)
      event = fake_event.new("rug-b-2012-11-01", Rails.root.join("data/rug-b/rug-b-2012-11-01/event.yml").to_s, series, [])
      queried_slugs = nil

      Static::DataImporter.stub(:event_for, event) do
        Static::DataImporter.stub(:series_for, series) do
          ::Event.stub(:where, ->(slug:) { (queried_slugs = slug) && [] }) do
            assert_empty Static::DataImporter.finalize!(["data/rug-b/rug-b-2012-11-01/videos.yml"], logger: ->(_) {})
          end
        end
      end

      assert_equal [], queried_slugs
    end

    test "finalize! updates the frequency of the series of a deleted event" do
      calls = []
      fake_series = Struct.new(:slug, :file_path) do
        define_method(:event_series_record) { :series_record }
        define_method(:merge_old_events!) { |_record| }
        define_method(:update_frequency!) { |record| calls << [:frequency, slug, record] }
      end
      series = fake_series.new("rug-b", Rails.root.join("data/rug-b/series.yml").to_s)
      looked_up = []

      Static::DataImporter.stub(:event_for, nil) do
        Static::DataImporter.stub(:series_for, ->(path) { (looked_up << path) && series }) do
          assert_empty Static::DataImporter.finalize!(["data/rug-b/rug-b-2012-11-01/event.yml"], logger: ->(_) {})
        end
      end

      assert_equal [Rails.root.join("data/rug-b/rug-b-2012-11-01").to_s], looked_up
      assert_equal [[:frequency, "rug-b", :series_record]], calls
    end

    test "sync runs a full incremental pass when the watcher reports a folder" do
      received = :unset

      Static::DataImporter.stub(:changes, []) do
        Static::DataImporter.stub(:seed_changed!, ->(only:, logger:) {
          received = only
          {imported: 0, removed: 0, skipped: 0, failed: []}
        }) do
          Static::DataImporter.sync([Rails.root.join("data/wnb-rb/wnb-rb-2024-03-26").to_s], logger: ->(_) {})
        end
      end

      assert_nil received
    end

    test "finalize! reports a failing series and forgets its fingerprint so it is retried" do
      relative = "data/rug-b/series.yml"
      ImportedFile.create!(file_path: relative, fingerprint: "current")
      fake_series = Struct.new(:slug, :file_path) do
        define_method(:event_series_record) { raise "boom" }
      end
      series = fake_series.new("rug-b", Rails.root.join(relative).to_s)

      Static::DataImporter.stub(:series_for, series) do
        failed = Static::DataImporter.finalize!([relative], logger: ->(_) {})

        assert_equal [relative], failed
      end

      assert_not ImportedFile.exists?(file_path: relative)
    end

    test "remove returns false when the event is not in the database" do
      Static::Event.stub(:find_by_slug, nil) do
        ::Event.stub(:find_by, nil) do
          assert_equal false, Static::DataImporter.remove("data/rubyconf/rubyconf-2024/sponsors.yml")
        end
      end
    end
  end
end
