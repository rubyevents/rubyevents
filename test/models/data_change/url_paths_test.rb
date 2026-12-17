require "test_helper"

class DataChange::UrlPathsTest < ActiveSupport::TestCase
  setup do
    @commit = DataCommit.create!(sha: "abc", subject: "Change", committed_at: Time.current)
    @talk = talks(:one)
    @talk.update!(static_id: "talk-one")
    @event = @talk.event
  end

  test "a talk shows on its page, its event's pages and its speakers' profiles" do
    paths = change("Static::Talk", "talk-one", "updated", field: "video_provider", from: "scheduled", to: "youtube").url_paths

    assert_includes paths, "/talks/#{@talk.slug}"
    assert_includes paths, "/events/#{@event.slug}"
    assert_includes paths, "/events/#{@event.slug}/talks"
    @talk.users.each { |user| assert_includes paths, "/profiles/#{user.to_param}" }
  end

  test "a talk moved to another event changes both events" do
    other = events(:future_conference)
    paths = change("Static::Talk", "talk-one", "updated", field: "event_id", from: other.slug, to: @event.slug).url_paths

    assert_includes paths, "/events/#{other.slug}/talks"
    assert_includes paths, "/events/#{@event.slug}/talks"
  end

  test "a removed talk changes the pages of its event and speakers from its values" do
    user = users(:marco)
    paths = change("Static::Talk", "gone", "removed", from: {"title" => "Gone", "event_id" => @event.slug, "speakers" => [user.name]}).url_paths

    assert_equal ["/events/#{@event.slug}", "/events/#{@event.slug}/talks", "/profiles/#{user.to_param}"], paths
  end

  test "event records change their event's pages" do
    assert_equal ["/events/#{@event.slug}", "/events/series/#{@event.series.slug}"], change("Static::Event", @event.slug, "updated", field: "location").url_paths
    assert_equal ["/events/#{@event.slug}/venue"], change("Static::Venue", @event.slug, "added").url_paths
    assert_equal ["/events/#{@event.slug}/schedule", "/events/#{@event.slug}/schedule/day/2026-09-10"], change("Static::Schedule::Day", "#{@event.slug}/2026-09-10", "updated", field: "grid").url_paths
    assert_equal ["/events/#{@event.slug}/cfp", "/cfp"], change("Static::CFP", "#{@event.slug}/https://example.com", "added").url_paths
  end

  test "a sponsor changes the event's sponsors page and the organization's page" do
    organization = organizations(:one)

    assert_equal ["/events/#{@event.slug}/sponsors", "/organizations/#{organization.slug}"], change("Static::Sponsor::Entry", "#{@event.slug}/#{organization.slug}", "added").url_paths
  end

  test "series sponsors change the series page" do
    series = @event.series

    assert_equal ["/events/series/#{series.slug}"], change("Static::Sponsor::Tier", "#{series.slug}/Gold", "added").url_paths
  end

  test "a speaker changes their profile" do
    user = users(:marco)

    assert_equal ["/profiles/#{user.to_param}"], change("Static::Speaker", user.slug, "updated", field: "bio").url_paths
  end

  test "a speaker whose slug in the data differs from the user's is found by their GitHub handle" do
    user = users(:marco)

    assert_equal ["/profiles/#{user.to_param}"], change("Static::Speaker", "another-slug", "added", to: {"name" => "Marco", "github" => user.github_handle}).url_paths
  end

  test "records that aren't in the database have no paths" do
    assert_empty change("Static::Event", "unknown", "removed").url_paths
    assert_empty change("Static::Venue", "unknown", "added").url_paths
  end

  test "a commit lists the paths of all its changes once" do
    change("Static::Venue", @event.slug, "updated", field: "name")
    change("Static::Venue", @event.slug, "updated", field: "address")

    assert_equal ["/events/#{@event.slug}/venue"], @commit.url_paths
  end

  private

  def change(record_type, key, action, field: nil, from: nil, to: nil)
    @commit.data_changes.create!(record_type: record_type, record_key: key, current_key: key, action: action, field: field, previous_value: from, new_value: to)
  end
end
