require "test_helper"

class SitemapsControllerTest < ActionDispatch::IntegrationTest
  test "includes canonical events in sitemap" do
    canonical_event = events(:railsconf_2017)
    duplicate_event = Event.create!(
      name: "RailsConf 2017 Alias",
      slug: "railsconf-2017-alias",
      series: canonical_event.series,
      canonical: canonical_event
    )

    get "/sitemap.xml"

    assert_response :success
    assert_equal "application/xml; charset=utf-8", response.content_type
    assert_includes response.body, "<loc>https://www.rubyevents.org#{event_path(canonical_event.slug)}</loc>"
    assert_not_includes response.body, "<loc>https://www.rubyevents.org#{event_path(duplicate_event.slug)}</loc>"
  end
end
