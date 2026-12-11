namespace :chapters do
  desc "Create chapters from timestamps in talk descriptions"
  task from_descriptions: :environment do
    created = 0

    Talk.where.missing(:chapters).where("description LIKE ?", "%:%").find_each do |talk|
      next unless talk.chapterable?

      chapters = Talk::Chapter.normalize(Talk::Chapter::DescriptionParser.parse(talk.description), duration: talk.duration_in_seconds)
      next if chapters.empty?

      Talk::Chapter.replace_for!(talk, chapters, source: :description)
      created += 1
    end

    puts "Created chapters from descriptions for #{created} talks"
  end

  desc "Enqueue AI chapter generation for talks with a transcript and no chapters (LIMIT=50)"
  task generate: :environment do
    limit = ENV.fetch("LIMIT", 50).to_i

    talks = Talk.where.missing(:chapters).where(id: Talk::Transcript.select(:talk_id)).order(date: :desc)
    enqueued = 0

    talks.find_each do |talk|
      break if enqueued >= limit
      next unless talk.chapterable?

      talk.agents.generate_chapters_later
      enqueued += 1
    end

    puts "Enqueued chapter generation for #{enqueued} talks"
  end
end
