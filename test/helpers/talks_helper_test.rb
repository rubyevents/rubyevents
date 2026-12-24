# frozen_string_literal: true

require "test_helper"

class TalksHelperTest < ActionView::TestCase
  test "talk preview prefers the opening paragraph over a longer description" do
    opening = "Learn how to identify slow Rails queries with the development log and use eager loading to eliminate repeated database calls on a busy index page."
    talk = Talk.new(summary: opening, description: "A detailed introduction to Rails performance. " * 5)

    assert_equal opening, talk_preview_text(talk)
  end

  test "talk preview uses the summary without a description" do
    talk = Talk.new(summary: "Learn to profile Ruby applications.", description: nil)

    assert_equal "Learn to profile Ruby applications.", talk_preview_text(talk)
  end

  test "talk preview skips headings and returns plain text from Markdown" do
    talk = Talk.new(summary: <<~MARKDOWN)
      ## Overview

      ### Queries
      Use **eager loading** with `includes` in
      [Rails](https://rubyonrails.org) to *avoid* N+1 queries.
    MARKDOWN

    assert_equal "Use eager loading with includes in Rails to avoid N+1 queries.", talk_preview_text(talk)
  end

  test "talk preview falls back to the original description when the summary has no prose" do
    [nil, "  ", "## Overview", "## Topics\n\n- Ruby\n- Rails"].each do |summary|
      talk = Talk.new(summary: summary, description: "An introduction to Ruby & Rails.")

      assert_equal talk.description, talk_preview_text(talk)
    end
  end

  test "talk preview is nil when summary and description are blank" do
    assert_nil talk_preview_text(Talk.new(summary: " ", description: ""))
  end

  test "talk preview excludes bullets and subsequent paragraphs" do
    talk = Talk.new(summary: "Explore Ruby concurrency.\n- Threads\n- Fibers\n\nCompare their performance.")

    assert_equal "Explore Ruby concurrency.", talk_preview_text(talk)
  end

  test "google_slides_embed_url converts edit URL to embed URL" do
    url = "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms/edit"
    assert_equal "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms/embed",
      google_slides_embed_url(url)
  end

  test "google_slides_embed_url converts view URL to embed URL" do
    url = "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms/view"
    assert_equal "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms/embed",
      google_slides_embed_url(url)
  end

  test "google_slides_embed_url converts published URL to embed URL" do
    url = "https://docs.google.com/presentation/d/e/2PACX-1vSomePublishedId/pub"
    assert_equal "https://docs.google.com/presentation/d/e/2PACX-1vSomePublishedId/embed",
      google_slides_embed_url(url)
  end

  test "google_slides_embed_url handles bare presentation ID without action segment" do
    url = "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms"
    assert_equal "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms/embed",
      google_slides_embed_url(url)
  end

  test "google_slides_embed_url is idempotent on already-embed URL" do
    url = "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms/embed"
    assert_equal url, google_slides_embed_url(url)
  end

  test "google_slides_embed_url strips query string" do
    url = "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms/edit?usp=sharing"
    assert_equal "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms/embed",
      google_slides_embed_url(url)
  end

  test "google_slides_embed_url strips URL fragment" do
    url = "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms/edit#slide=id.p"
    assert_equal "https://docs.google.com/presentation/d/1BxiMVs0XRA5nFMdKvBdBZjgmUUqptlbs74OgVE2upms/embed",
      google_slides_embed_url(url)
  end

  test "google_slides_embed_url returns nil for nil input" do
    assert_nil google_slides_embed_url(nil)
  end

  test "google_slides_embed_url returns nil for non-Google URLs" do
    assert_nil google_slides_embed_url("https://speakerdeck.com/someone/talk")
  end

  test "google_slides_embed_url returns nil for other Google Docs types" do
    assert_nil google_slides_embed_url("https://docs.google.com/document/d/someDocId/edit")
  end

  test "google_slides_embed_url returns nil for invalid URLs" do
    assert_nil google_slides_embed_url("not a url")
  end
end
