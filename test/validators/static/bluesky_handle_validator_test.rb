# frozen_string_literal: true

require "test_helper"

class Static::BlueskyHandleValidatorTest < ActiveSupport::TestCase
  test "allows full handles" do
    assert_empty errors_for("chaelcodes.bsky.social")
    assert_empty errors_for("chael.codes")
  end

  test "allows a blank handle" do
    assert_empty errors_for("")
  end

  test "flags a handle without a domain and suggests the full handle" do
    assert_equal [[4, %(bluesky "chaelcodes" has no domain, use the full handle instead, like "chaelcodes.bsky.social" or the speaker's own domain)]], errors_for("chaelcodes")
  end

  private

  def errors_for(handle)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "speakers.yml")
      File.write(path, <<~YAML)
        ---
        - name: Rachael Wright-Munn
          github: chaelcodes
          bluesky: "#{handle}"
          slug: rachael-wright-munn
      YAML

      Static::Speaker.in_file(path).flat_map do |speaker|
        speaker.valid?
        speaker.errors.map { |error| [speaker.error_location(error)&.start_line, error.full_message] }
      end
    end
  end
end
