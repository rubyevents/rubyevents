# Extracts YouTube-style chapters ("00:00 Intro") from a talk description.
#
class Talk::Chapter::DescriptionParser
  LINE = /\A\s*(?:[-*•]\s*)?[(\[]?(?<time>(?:\d{1,2}:)?\d{1,2}:\d{2})[)\]]?\s*(?:[-–—:|]\s*)?(?<title>.+?)\s*\z/

  def self.parse(text)
    new(text).chapters
  end

  def initialize(text)
    @text = text.to_s
  end

  def chapters
    @text.each_line.filter_map { |line| parse_line(line) }
  end

  private

  def parse_line(line)
    match = LINE.match(line.strip)
    return unless match

    {start_seconds: to_seconds(match[:time]), title: match[:title]}
  end

  def to_seconds(time)
    time.split(":").map(&:to_i).reduce(0) { |total, part| (total * 60) + part }
  end
end
