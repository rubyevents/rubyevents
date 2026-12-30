require "test_helper"

class Static::SpeakerTest < ActiveSupport::TestCase
  include StaticSpeakersSandbox

  test "find_by name" do
    speaker = Static::Speaker.find_by(name: "Aaron Patterson")

    assert_instance_of Static::Speaker, speaker
    assert_equal "tenderlove", speaker.github
  end

  test "find_by name falls back to aliases" do
    speaker = Static::Speaker.all.find { |record| Array(record["aliases"]).first&.dig("name") }
    speaker_name = speaker.name
    alias_name = speaker["aliases"].first["name"]

    assert_equal speaker_name, Static::Speaker.find_by(name: alias_name).name
  end

  test "find_by slug and github" do
    assert_equal "Aaron Patterson", Static::Speaker.find_by(slug: "aaron-patterson").name
    assert_equal "Aaron Patterson", Static::Speaker.find_by(github: "tenderlove").name
  end

  test "find_by name falls back to the GitHub handle" do
    assert_equal "Aaron Patterson", Static::Speaker.find_by(name: "tenderlove").name
    assert_equal "Aaron Patterson", Static::Speaker.find_by(name: "TenderLove").name
  end

  test "known_reference? includes GitHub handles" do
    assert Static::Speaker.known_reference?("Aaron Patterson")
    assert Static::Speaker.known_reference?("tenderlove")
    assert_not Static::Speaker.known_reference?("Nobody #{SecureRandom.hex(4)}")
  end

  test "find_by returns nil for unknown speakers" do
    assert_nil Static::Speaker.find_by(name: "Nobody #{SecureRandom.hex(4)}")
  end

  test "find_by falls back to a scan for non-indexed fields" do
    assert_equal "Aaron Patterson", Static::Speaker.find_by(twitter: Static::Speaker.find_by(name: "Aaron Patterson").twitter).name
  end

  test "find_or_create_by returns an existing speaker without writing" do
    assert_no_changes -> { File.read(@sandboxed_speakers_file.path) } do
      assert_equal "tenderlove", Static::Speaker.find_or_create_by(name: "Aaron Patterson").github
    end
  end

  test "find_or_create_by creates a missing speaker in the sandboxed file" do
    name = "Test Speaker #{SecureRandom.hex(4)}"

    speaker = Static::Speaker.find_or_create_by(name: name)

    assert_equal name, speaker.name
    assert_equal name.parameterize, speaker.slug
    assert_includes File.read(@sandboxed_speakers_file.path), name
    assert_not_includes File.read(Rails.root.join("data/speakers.yml")), name
  end

  test "find_by with several lookup keys prefers slug, then github, then name" do
    assert_equal "Aaron Patterson", Static::Speaker.find_by(name: "Nobody", github: "tenderlove").name
    assert_equal "Aaron Patterson", Static::Speaker.find_by(name: " Aaron Patterson ").name
  end

  test "upsert updates an existing speaker and returns the record" do
    speaker = Static::Speaker.upsert(name: "Aaron Patterson", github: "", website: " https://tenderlovemaking.com ")

    assert_instance_of Static::Speaker, speaker
    assert_equal "tenderlove", speaker.github
    assert_equal "https://tenderlovemaking.com", speaker.website
    assert Static::Speaker.changed?

    Static::Speaker.save!

    assert_includes File.read(@sandboxed_speakers_file.path), "https://tenderlovemaking.com"
  end

  test "add raises on blank and duplicate speakers" do
    assert_raises(Static::Speaker::InvalidSpeakerError) { Static::Speaker.add(name: " ") }
    assert_raises(Static::Speaker::DuplicateSpeakerError) { Static::Speaker.add(name: "Aaron Patterson") }
    assert_raises(Static::Speaker::DuplicateSpeakerError) { Static::Speaker.add(name: "Someone Else", github: "tenderlove") }
  end

  test "add_alias and assign edit a speaker" do
    speaker = Static::Speaker.find_by(name: "Aaron Patterson")

    speaker.add_alias(name: "Tenderlove Patterson")
    speaker.assign(twitter: "  ", mastodon: " https://ruby.social/@tenderlove ")
    speaker.save!

    reloaded = Static::Speaker.find_by(name: "Tenderlove Patterson")
    assert_equal "Aaron Patterson", reloaded.name
    assert_equal "https://ruby.social/@tenderlove", reloaded.mastodon
    assert_includes reloaded["aliases"], {"name" => "Tenderlove Patterson", "slug" => "tenderlove-patterson"}
  end

  test "social_handle? is true when any social field is present" do
    assert Static::Speaker.find_by(name: "Aaron Patterson").social_handle?
    assert_not Static::Speaker.new(name: "Nobody").social_handle?
  end

  test "importing a renamed speaker without a GitHub handle renames their user and keeps the old slug as an alias" do
    user = User.create!(name: "Tom Heina", slug: "tom-heina")

    Dir.mktmpdir do |dir|
      path = File.join(dir, "speakers.yml")
      File.write(path, %(---\n- name: "Tom Heinan"\n  github: ""\n  slug: "tom-heinan"\n  aliases:\n    - name: "Tom Heina"\n      slug: "tom-heina"\n))

      Static::Speaker.with_path(path) { Static::Speaker.all.first.import!(index: false) }
    end

    assert_equal ["Tom Heinan", "tom-heinan"], [user.reload.name, user.slug]
    assert_equal user, User.find_by_slug_or_alias("tom-heina")
    assert_equal 1, User.where(name: ["Tom Heina", "Tom Heinan"]).count
  end

  test "import_all! skips an alias whose name belongs to another user and imports the remaining ones" do
    user = User.create!(name: "Alias Owner", slug: "alias-owner")
    other = User.create!(name: "Other Person", slug: "other-person")
    taken = Alias.create!(aliasable: other, name: "Taken Name", slug: "old-taken-slug")

    output = import_speaker_with_aliases("Taken Name" => "taken-name", "Free Name" => "free-name")

    assert_match "conflicts with the same name on User #{other.id}", output
    assert_equal [other, "old-taken-slug"], [taken.reload.aliasable, taken.slug]
    assert_equal [["Free Name", "free-name"]], Alias.where(aliasable: user).pluck(:name, :slug)
  end

  test "import_all! keeps the existing alias when the user already has the name under another slug" do
    user = User.create!(name: "Alias Owner", slug: "alias-owner")
    Alias.create!(aliasable: user, name: "Taken Name", slug: "old-taken-slug")

    import_speaker_with_aliases("Taken Name" => "taken-name", "Free Name" => "free-name")

    assert_equal [["Free Name", "free-name"], ["Taken Name", "old-taken-slug"]], Alias.where(aliasable: user).order(:name).pluck(:name, :slug)
  end

  test "with_path points the model at another file temporarily" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "speakers.yml")
      File.write(path, %(---\n- name: "Only Speaker"\n  github: ""\n  slug: "only-speaker"\n))

      Static::Speaker.with_path(path) do
        assert_equal ["Only Speaker"], Static::Speaker.all.names
      end

      assert_operator Static::Speaker.count, :>, 1
    end
  end

  test "import_all! only imports speakers that differ from their user" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "speakers.yml")
      File.write(path, <<~YAML)
        ---
        - name: "With Handle"
          github: "With-Handle"
          slug: "with-handle"
          twitter: "@withhandle"
          website: "withhandle.example"
          aliases:
            - name: "Handle Alias"
              slug: "handle-alias"

        - name: "Without Handle"
          github: ""
          slug: "without-handle"
      YAML

      Static::Speaker.with_path(path) do
        assert_equal ["With Handle", "Without Handle"], imported_speakers
        assert_empty imported_speakers

        with_handle = User.find_by!(slug: "with-handle")
        without_handle = User.find_by!(slug: "without-handle")

        with_handle.update_columns(twitter: "old")
        assert_equal ["With Handle"], imported_speakers
        assert_equal "withhandle", with_handle.reload.twitter

        with_handle.update_columns(slug: "old-slug")
        assert_equal ["With Handle"], imported_speakers
        assert_equal "with-handle", with_handle.reload.slug

        Alias.where(aliasable: with_handle).delete_all
        assert_equal ["With Handle"], imported_speakers
        assert_equal [["Handle Alias", "handle-alias"]], Alias.where(aliasable: with_handle).pluck(:name, :slug)

        without_handle.update_columns(name: "Old Name")
        assert_equal ["Without Handle"], imported_speakers
        assert_equal "Without Handle", without_handle.reload.name
      end
    end
  end

  test "import_all! imports the remaining speakers and then raises when one fails to save" do
    invalid = ActiveRecord::RecordInvalid.new(::User.new)
    imported = []
    speakers = %w[First Broken Last].map do |name|
      speaker = Struct.new(:name, :github).new(name, name.downcase)
      speaker.define_singleton_method(:import!) { |**| (name == "Broken") ? raise(invalid) : imported << name && nil }
      speaker
    end

    Static::Speaker.stub(:all, speakers) do
      error = assert_raises(Static::ImportError) { Static::Speaker.import_all!(index: false) }

      assert_match "Broken", error.message
    end

    assert_equal %w[First Last], imported
  end

  private

  def imported_speakers
    names = []
    import = Static::Speaker.instance_method(:import!)

    Static::Speaker.define_method(:import!) do |**options|
      names << name
      import.bind_call(self, **options)
    end

    capture_io { Static::Speaker.import_all!(index: false) }
    names
  ensure
    Static::Speaker.define_method(:import!, import)
  end

  def import_speaker_with_aliases(aliases)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "speakers.yml")
      list = aliases.map { |name, slug| %(    - name: "#{name}"\n      slug: "#{slug}"\n) }.join
      File.write(path, %(---\n- name: "Alias Owner"\n  github: ""\n  slug: "alias-owner"\n  aliases:\n#{list}))

      capture_io { Static::Speaker.with_path(path) { Static::Speaker.import_all!(index: false) } }.first
    end
  end
end
