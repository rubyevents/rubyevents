require "test_helper"

class ListSpeakerTalksToolTest < ActiveSupport::TestCase
  include StaticDataSandbox
  include StaticSpeakersSandbox

  test "returns the talks of a speaker, newest first, without using the database" do
    with_talks do
      result = assert_no_queries { RecordTools.all.fetch("list_speaker_talks").new.execute(speaker: "Matz") }

      assert_equal "matz", result[:speaker]
      assert_equal 3, result[:total_count]
      assert_equal ["by-handle", "by-alias", "by-name"], result[:talks].pluck(:id)
      assert_equal(
        {id: "by-name", title: "By Name", kind: "talk", speakers: ["Matz"], date: "2024-01-01", event_id: "testconf-2024", video_provider: "youtube", video_id: "abc", slides_url: "https://speakerdeck.com/matz/by-name"},
        result[:talks].last
      )
    end
  end

  test "finds a speaker by slug, alias and GitHub handle" do
    with_talks do
      ["matz", "Yukihiro Matsumoto", "matz-github"].each do |name|
        assert_equal "matz", RecordTools.all.fetch("list_speaker_talks").new.execute(speaker: name)[:speaker]
      end
    end
  end

  test "returns an error when the speaker is not found" do
    with_talks do
      assert_equal({error: "Speaker 'Nobody' not found. Use search_speakers to find its slug."}, RecordTools.all.fetch("list_speaker_talks").new.execute(speaker: "Nobody"))
    end
  end

  private

  def with_talks
    with_static_data_dir do |root|
      directory = File.join(root, "data/testconf/testconf-2024")
      FileUtils.mkdir_p(directory)

      File.write(@sandboxed_speakers_file.path, <<~YAML)
        ---
        - name: "Matz"
          github: "matz-github"
          slug: "matz"
          aliases:
            - name: "Yukihiro Matsumoto"
              slug: "yukihiro-matsumoto"
        - name: "DHH"
          github: "dhh"
          slug: "dhh"
      YAML
      Static::Speaker.unload!

      File.write(File.join(root, "data/testconf/series.yml"), <<~YAML)
        ---
        name: "TestConf"
        kind: "conference"
      YAML
      File.write(File.join(directory, "event.yml"), <<~YAML)
        ---
        id: "testconf-2024"
        title: "TestConf 2024"
        kind: "conference"
      YAML
      File.write(File.join(directory, "videos.yml"), <<~YAML)
        ---
        - id: "by-name"
          title: "By Name"
          date: "2024-01-01"
          video_provider: "youtube"
          video_id: "abc"
          slides_url: "https://speakerdeck.com/matz/by-name"
          speakers:
            - "Matz"
        - id: "by-alias"
          title: "By Alias"
          date: "2024-01-02"
          video_provider: "not_recorded"
          video_id: "by-alias"
          speakers:
            - "Yukihiro Matsumoto"
        - id: "by-handle"
          title: "By Handle"
          date: "2024-01-03"
          video_provider: "not_recorded"
          video_id: "by-handle"
          speakers:
            - "DHH"
            - "matz-github"
        - id: "other"
          title: "Other"
          date: "2024-01-04"
          video_provider: "not_recorded"
          video_id: "other"
          speakers:
            - "DHH"
      YAML

      yield
    end
  end
end
