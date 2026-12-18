require "test_helper"
require "generators/talk/talk_generator"
require "#{Rails.root}/app/schemas/video_schema"

class TalkGeneratorTest < Rails::Generators::TestCase
  tests TalkGenerator

  setup do
    self.class.destination Dir.mktmpdir("talk_generator", Rails.root.join("tmp").to_s)
  end

  teardown do
    FileUtils.remove_entry(destination_root)
  end

  test "creates minimum videos.yml with valid yaml" do
    seed_speakers_file
    videos_file_path = File.join(destination_root, "data/rubyconf/2024/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2024"
    ]

    assert_valid_file videos_file_path do |content|
      assert_match(/id: "talk-by-todo-2024"/, content)
      assert_match(/title: "Talk by TODO"/, content)
      assert_match(/description: "" # TODO/, content)
      assert_no_match(/kind:/, content)
      assert_match(/language: "English"/, content)
    end
  end

  test "creates maximum videos.yml with valid yaml" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2025/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2025",
      "--title", "Keynote: Jane Doe",
      "--description", "An insightful talk about Ruby and its future.",
      "--kind", "keynote",
      "--language", "Japanese",
      "--date", "2025-09-15",
      "--track", "Main Stage",
      "--slides-url", "https://speakerdeck.com/jane/doe",
      "--speakers", "Jane Doe"
    ]

    assert_valid_file videos_file_path do |content|
      assert_match(/title: "Keynote: Jane Doe"/, content)
      assert_match(/description: |-\n\sAn insightful talk about Ruby and its future\./, content)
      assert_match(/kind: "keynote"/, content)
      assert_match(/language: "Japanese"/, content)
      assert_match(/date: "2025-09-15"/, content)
      assert_match(/track: "Main Stage"/, content)
      assert_match(/slides_url: "https:\/\/speakerdeck.com\/jane\/doe"/, content)
      assert_match(/- Jane Doe/, content)
    end
  end

  test "finds event series from static event if not provided" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/tropicalrb/tropical-on-rails-2026/videos.yml")
    run_generator ["--event", "tropical-on-rails-2026", "--title", "Keynote: Marco Roth", "--speakers", "Marco Roth"]

    assert_valid_file videos_file_path do |content|
      assert_match(/\S/, content)
    end
  end

  # Video kind tests
  test "infers a non-default kind from the title when --kind is omitted" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2030/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2030",
      "--title", "Keynote: Jane Doe",
      "--speakers", "Jane Doe"
    ]
    assert_valid_file videos_file_path do |content|
      assert_match(/title: "Keynote: Jane Doe"/, content)
      assert_match(/kind: "keynote"/, content)
    end
  end

  test "does not write a kind when the title classifies as the default talk" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2031/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2031",
      "--title", "Building Better APIs",
      "--speakers", "Jane Doe"
    ]

    assert_valid_file videos_file_path do |content|
      assert_match(/title: "Building Better APIs"/, content)
      assert_no_match(/kind:/, content)
    end
  end

  test "an explicit --kind wins over the title inference" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2032/videos.yml")

    run_generator [
      "--event-series", "rubyconf",
      "--event", "2032",
      "--title", "Keynote: Jane Doe",
      "--kind", "panel",
      "--speakers", "Jane Doe"
    ]

    assert_valid_file videos_file_path do |content|
      assert_match(/kind: "panel"/, content)
    end
  end

  test "writes an explicit --kind talk that overrides a non-default classification" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2033/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2033",
      "--title", "Welcome to Authentication Hell",
      "--kind", "talk",
      "--speakers", "Jane Doe"
    ]

    assert_valid_file videos_file_path do |content|
      assert_match(/title: "Welcome to Authentication Hell"/, content)
      assert_match(/kind: "talk"/, content)
    end
  end

  test "keeps talks with the same speaker apart using the kind" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2034/videos.yml")
    run_generator ["--event-series", "rubyconf", "--event", "2034", "--title", "Building Better APIs", "--speakers", "Jane Doe"]
    run_generator ["--event-series", "rubyconf", "--event", "2034", "--title", "Keynote: Jane Doe", "--kind", "keynote", "--speakers", "Jane Doe"]

    assert_valid_file videos_file_path do |content|
      assert_match(/id: "jane-doe-2034"/, content)
      assert_match(/id: "jane-doe-keynote-2034"/, content)
    end
  end

  # Updates existing videos.yml entries
  test "update videos.yml if called twice" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2026/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2026",
      "--title", "Keynote: Jane Doe",
      "--speakers", "Jane Doe"
    ]
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2026",
      "--id", "jane-doe-keynote-2026",
      "--title", "Keynote: Talks about Talks"
    ]

    assert_valid_file videos_file_path do |content|
      assert_no_match(/title: "Keynote: Jane Doe"/, content)
      assert_match(/title: "Keynote: Talks about Talks"/, content)
      assert_match(/id: "jane-doe-keynote-2026"/, content)
      assert_match(/- Jane Doe/, content)
    end
  end

  test "writes languages for a talk given in more than one language" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2027/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2027",
      "--title", "Ruby Committers and the World",
      "--languages", "English", "Japanese",
      "--speakers", "Jane Doe"
    ]

    assert_valid_file videos_file_path do |content|
      assert_match(/languages:\n    - "English"\n    - "Japanese"/, content)
      assert_no_match(/language: /, content)
    end
  end

  test "updating a talk to languages replaces its language" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2028/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2028",
      "--title", "A Bilingual Talk",
      "--speakers", "Jane Doe"
    ]
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2028",
      "--id", "jane-doe-2028",
      "--languages", "English", "Japanese"
    ]

    assert_valid_file videos_file_path do |content|
      assert_match(/languages:\n    - "?English"?\n    - "?Japanese"?/, content)
      assert_no_match(/language: /, content)
    end
  end

  test "refuses both --language and --languages" do
    seed_speakers_file

    assert_raises(Thor::Error) do
      run_generator [
        "--event-series", "rubyconf",
        "--event", "2029",
        "--language", "English",
        "--languages", "English", "Japanese"
      ], debug: true
    end
  end

  test "update maximum videos.yml entry" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2025/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2025",
      "--title", "Keynote: Jane Doe",
      "--description", "An insightful talk about Ruby and its future.",
      "--kind", "keynote",
      "--language", "Japanese",
      "--date", "2025-09-15",
      "--start-time", "09:00",
      "--end_time", "10:00",
      "--track", "Main Stage",
      "--slides-url", "https://speakerdeck.com/jane/doe",
      "--speakers", "Jane Doe", "John Smith"
    ]

    run_generator [
      "--event-series", "rubyconf",
      "--event", "2025",
      "--id", "jane-doe-john-smith-keynote-2025",
      "--title", "Workshop: Jane Doe",
      "--description", "A workshop about Ruby!",
      "--kind", "workshop",
      "--language", "English",
      "--date", "2025-09-16",
      "--start-time", "13:30",
      "--end_time", "15:00",
      "--track", "Workshop",
      "--slides-url", "https://speakerdeck.com/jane/doe/workshop",
      "--speakers", "Jane Doe", "John Smith"
    ]

    assert_valid_file videos_file_path do |content|
      assert_equal 1, content.scan("- id:").size
      assert_match(/id: "jane-doe-john-smith-workshop-2025"/, content)
      assert_match(/title: "Workshop: Jane Doe"/, content)
      assert_match(/description: "A workshop about Ruby!"/, content)
      assert_match(/kind: "workshop"/, content)
      assert_match(/language: "English"/, content)
      assert_match(/date: "2025-09-16"/, content)
      assert_match(/start_time: "13:30"/, content)
      assert_match(/end_time: "15:00"/, content)
      assert_match(/track: "Workshop"/, content)
      assert_match(%r{slides_url: "https://speakerdeck.com/jane/doe/workshop"}, content)
      assert_no_match(/Keynote/, content)
      assert_no_match(/Japanese/, content)
      assert_no_match(/Main Stage/, content)
      assert_match(/- Jane Doe/, content)
      assert_match(/- John Smith/, content)
    end
  end

  test "updating with --id does not append a new entry" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2036/videos.yml")
    run_generator ["--event-series", "rubyconf", "--event", "2036", "--title", "Building Better APIs", "--speakers", "Jane Doe"]
    run_generator ["--event-series", "rubyconf", "--event", "2036", "--id", "jane-doe-2036", "--description", "Updated description."]

    assert_valid_file videos_file_path do |content|
      assert_equal 1, content.scan(/^- id:/).size
      assert_match(/id: "jane-doe-2036"/, content)
      assert_match(/Updated description\./, content)
    end
  end

  test "fails when --id is an old_id" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2037/videos.yml")
    run_generator ["--event-series", "rubyconf", "--event", "2037", "--title", "Building Better APIs", "--speakers", "Jane Doe"]

    file = Static::Talk.in_file(videos_file_path)
    file.find_by(id: "jane-doe-2037")["old_id"] = "jane-doe-rubyconf-old-2037"
    file.save!

    stderr = capture(:stderr) do
      run_generator ["--event-series", "rubyconf", "--event", "2037", "--id", "jane-doe-rubyconf-old-2037", "--title", "New Title"]
    end

    assert_includes stderr, "No talk with id 'jane-doe-rubyconf-old-2037' found"
    assert_includes stderr, "Available ids:\n  jane-doe-2037"
  end

  test "fails when --id does not match an existing talk and lists the available ids" do
    seed_speakers_file

    run_generator ["--event-series", "rubyconf", "--event", "2035", "--title", "Keynote: Jane Doe", "--speakers", "Jane Doe"]

    stderr = capture(:stderr) do
      run_generator ["--event-series", "rubyconf", "--event", "2035", "--id", "john-smith-2035", "--title", "Building Better APIs", "--speakers", "John Smith"]
    end

    assert_includes stderr, "No talk with id 'john-smith-2035' found"
    assert_includes stderr, "Available ids:\n  jane-doe-keynote-2035"
  end

  test "updates id properly when title changed" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2036/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2036",
      "--title", "Building Better APIs",
      "--speakers", "TODO"
    ]
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2036",
      "--id", "building-better-apis-2036",
      "--title", "Revenge of the APIs: ACT II"
    ]

    assert_valid_file videos_file_path do |content|
      assert_equal 1, content.scan(/^- id:/).size
      assert_match(/id: "revenge-of-the-apis-act-ii-2036"/, content)
      assert_match(/video_id: "revenge-of-the-apis-act-ii-2036"/, content)
      assert_no_match(/building-better-apis-2036/, content)
    end
  end

  test "updates id properly when kind changed" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2035/videos.yml")
    run_generator ["--event-series", "rubyconf", "--event", "2035", "--title", "Building Better APIs", "--speakers", "Jane Doe"]
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2035",
      "--title", "Keynote: Jane Doe",
      "--kind", "keynote",
      "--speakers", "Jane Doe"
    ]
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2035",
      "--id", "jane-doe-keynote-2035",
      "--kind", "panel"
    ]

    assert_valid_file videos_file_path do |content|
      assert_equal 2, content.scan(/^- id:/).size
      assert_match(/id: "jane-doe-2035"/, content)
      assert_match(/id: "jane-doe-panel-2035"/, content)
      assert_no_match(/jane-doe-keynote-2035/, content)
    end
  end

  test "updates id properly when speakers changed" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2035/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2035",
      "--title", "Building Better APIs",
      "--speakers", "TODO"
    ]
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2035",
      "--id", "building-better-apis-2035",
      "--speakers", "Jane Doe"
    ]

    assert_valid_file videos_file_path do |content|
      assert_equal 1, content.scan(/^- id:/).size
      assert_match(/id: "jane-doe-2035"/, content)
      assert_match(/- Jane Doe/, content)
    end
  end

  test "append to videos.yml if called with a different details" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2027/videos.yml")
    run_generator ["--event-series", "rubyconf", "--event", "2027", "--title", "Keynote: Jane Doe", "--speakers", "Jane Doe", "--kind", "keynote"]
    run_generator ["--event-series", "rubyconf", "--event", "2027", "--title", "RubyEvents is great", "--speakers", "Rachael Wright-Munn", "Marco Roth"]
    run_generator ["--event-series", "rubyconf", "--event", "2027", "--title", "Future of Ruby Panel", "--kind", "panel", "--speakers", "Rachael Wright-Munn", "Marco Roth", "Jane Doe", "Another Speaker"]

    assert_valid_file videos_file_path do |content|
      assert_match(/title: "Keynote: Jane Doe"/, content)
      assert_match(/id: "jane-doe-keynote-2027"/, content)
      assert_match(/title: "RubyEvents is great"/, content)
      assert_match(/- Jane Doe/, content)
      assert_match(/- Rachael Wright-Munn/, content)
      assert_match(/- Marco Roth/, content)
      assert_match(/title: "Future of Ruby Panel"/, content)
      assert_match(/id: "future-of-ruby-panel-2027"/, content)
    end
  end

  # Lightning Talk Tests
  test "creates minimum lightning talk entry when lightning_talks option is true" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2028/videos.yml")
    run_generator ["--event-series", "rubyconf",
      "--event", "2028",
      "--lightning-talks"]

    assert_valid_file videos_file_path do |content|
      assert_match(/kind: "lightning_talk"/, content)
      assert_match(/title: "Lightning Talks"/, content)
      assert_match(/description: |-\n\sLightning talks./, content)
      assert_match(/language: "English"/, content)
      assert_match(/talks: \[\]/, content)
    end
  end

  test "creates maximum lightning talk entry when lightning_talks option is true" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2029/videos.yml")
    run_generator ["--event-series", "rubyconf",
      "--event", "2029",
      "--title", "Lightning Round",
      "--description", "Quick talks",
      "--date", "2029-09-15",
      "--language", "English",
      "--lightning-talks"]

    assert_valid_file videos_file_path do |content|
      assert_match(/kind: "lightning_talk"/, content)
      assert_match(/title: "Lightning Round"/, content)
      assert_match(/description: |-\n\sQuick talks/, content)
      assert_match(/language: "English"/, content)
      assert_match(/talks: \[\]/, content)
    end
  end

  # TalkGenerator updates speakers
  test "adds unknown speakers to data/speakers.yml with generated slugs" do
    seed_speakers_file

    run_generator ["--event-series", "rubyconf", "--event", "2040", "--title", "Keynote: Jane Doe", "--speakers", "Jane Doe", "John Smith"]

    speakers = read_speakers_file
    assert_equal [
      {"name" => "Jane Doe", "github" => "", "slug" => "jane-doe"},
      {"name" => "John Smith", "github" => "", "slug" => "john-smith"}
    ], speakers
  end

  test "only adds speakers that don't exist in data/speakers.yml" do
    seed_speakers_file(<<~YAML)
      ---
      - name: Jane Doe
        slug: jane-doe
    YAML

    run_generator ["--event-series", "rubyconf", "--event", "2041", "--title", "Keynote: Jane Doe", "--speakers", "Jane Doe", "New Person"]

    speakers = read_speakers_file
    assert_equal 2, speakers.size
    assert_equal "Jane Doe", speakers.first["name"]
    assert_equal({"name" => "New Person", "github" => "", "slug" => "new-person"}, speakers.last)
  end

  test "does not add speakers that are known from their alias" do
    seed_speakers_file(<<~YAML)
      ---
      - name: Jane Doe
        slug: jane-doe
        aliases:
          - name: JD
            slug: jane-doe
    YAML

    run_generator ["--event-series", "rubyconf", "--event", "2042", "--title", "Keynote by JD", "--speakers", "JD"]

    speakers = read_speakers_file
    assert_equal 1, speakers.size
    assert_equal "Jane Doe", speakers.first["name"]
  end

  test "adds a speaker listed twice only once" do
    seed_speakers_file

    run_generator ["--event-series", "rubyconf", "--event", "2044", "--title", "Double Trouble", "--speakers", "Jane Doe", "Jane Doe"]

    assert_equal [
      {"name" => "Jane Doe", "github" => "", "slug" => "jane-doe"}
    ], read_speakers_file
  end

  test "reports a red message and continues when speaker sync fails" do
    seed_speakers_file

    videos_file_path = File.join(destination_root, "data/rubyconf/2045/videos.yml")
    stderr = capture(:stderr) do
      run_generator ["--event-series", "rubyconf", "--event", "2045", "--title", "Broken Speaker", "--speakers", ""]
    end

    assert_includes stderr, "Could not sync speakers"
    assert_includes stderr, "Speaker name cannot be blank"

    assert_file videos_file_path do |content|
      assert_match(/id: "/, content)
    end
    assert_empty read_speakers_file
  end

  # Schedule a talk
  test "schedule an existing talk with a date and time" do
    seed_speakers_file
    videos_file_path = File.join(destination_root, "data/rubyconf/2026/videos.yml")
    run_generator [
      "--event-series", "rubyconf",
      "--event", "2026",
      "--title", "The little schema that could (...but should it?)",
      "--speakers", "Andy Andrea"
    ]

    run_generator [
      "--event-series", "rubyconf",
      "--event", "2026",
      "--id", "andy-andrea-2026",
      "--date", "2026-07-14",
      "--start-time", "16:15",
      "--end-time", "17:00",
      "--track", "Workshop Studio"
    ]

    assert_valid_file videos_file_path do |content|
      assert_match(/id: "andy-andrea-2026"/, content)
      assert_match(/date: "2026-07-14"/, content)
      assert_match(/start_time: "16:15"/, content)
      assert_match(/end_time: "17:00"/, content)
      assert_match(/track: Workshop Studio/, content)
    end
  end

  def seed_speakers_file(content = "--- []\n")
    FileUtils.mkdir_p(File.dirname(speakers_file_path))
    File.write(speakers_file_path, content)
  end

  def read_speakers_file
    Yerba.parse_file(speakers_file_path).to_a
  end

  def speakers_file_path
    File.join(destination_root, "data", "speakers.yml")
  end

  def assert_valid_file(file_path, msg = nil, &block)
    errors = Static::Validators::Validator.video_validator_classes.flat_map do |validator|
      validator.new(file_path:).errors
    end
    assert_empty errors, msg || errors.map { |e| e.to_h["message"] }.join(", ")
    assert_file file_path, msg, &block
  end
end
