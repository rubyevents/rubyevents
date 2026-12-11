module Prompts
  module Talk
    class Chapters < Prompts::Base
      MODEL = "gpt-6.1-sol"

      def initialize(talk:)
        @talk = talk
      end

      private

      attr_reader :talk
      delegate :title, :description, :speakers, :event_name, :transcript, :duration_in_seconds, to: :talk

      def system_message
        "You are a helpful assistant skilled in structuring conference talk transcripts into chapters."
      end

      def prompt
        <<~PROMPT
          You are tasked with splitting a conference talk into chapters based on its transcript. Follow these steps carefully:

          1. First, review the metadata of the talk:
          <metadata>
            - title: #{title}
            - description: #{description}
            - speaker name: #{speakers.map(&:name).to_sentence}
            - event name: #{event_name}
            - duration in seconds: #{duration_in_seconds}
          </metadata>

          2. Next, read through the transcript. Each passage starts with its start time in seconds:
          <transcript>
          #{passages}
          </transcript>

          3. Split the talk into chapters:
            - The first chapter starts at 0 seconds
            - Start a new chapter where the speaker moves on to a new section, topic or demo
            - Use the start time of the passage where the new section begins
            - Each chapter is at least 30 seconds long
            - Aim for one chapter every 3 to 6 minutes, with between 3 and 15 chapters in total
            - Include the Q&A as its own chapter if there is one

          4. Write a title for each chapter:
            - At most 60 characters
            - Sentence case, no trailing punctuation
            - Describes what the chapter is about, not that it is a chapter ("Caching with Solid Cache", not "Part 2")
            - Written in the language of the transcript

          5. Format your answer as a JSON object with the following schema:
            {
              "chapters": [
                {"start_seconds": 0, "title": "Introduction"}
              ]
            }

          6. Ensure that the chapters are ordered by start time and based solely on the content of the transcript.
        PROMPT
      end

      def passages
        transcript.passages.map { |passage| "[#{passage.start_seconds.to_i}] #{passage.text}" }.join("\n")
      end

      def response_format
        {
          type: "json_schema",
          json_schema: {
            strict: true,
            name: "talk_chapters",
            schema: {
              type: "object",
              additionalProperties: false,
              required: ["chapters"],
              properties: {
                chapters: {
                  type: "array",
                  items: {
                    type: "object",
                    additionalProperties: false,
                    required: ["start_seconds", "title"],
                    properties: {
                      start_seconds: {type: "integer"},
                      title: {type: "string"}
                    }
                  }
                }
              }
            }
          }
        }
      end
    end
  end
end
