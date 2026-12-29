require "test_helper"

class AvoTopicTest < ActionDispatch::IntegrationTest
  setup do
    @topic = topics(:activerecord)
    sign_in_as(users(:admin))
  end

  test "should render the description as markdown" do
    @topic.update!(description: "Some **bold** text <script>alert(1)</script>")

    get "/admin/resources/topics/#{@topic.slug}"

    assert_response :success
    assert_select ".marksmith-rendered-body strong", "bold"
    assert_select ".marksmith-rendered-body script", false
  end

  test "should show a topic without a description" do
    @topic.update!(description: nil)

    get "/admin/resources/topics/#{@topic.slug}"

    assert_response :success
  end
end
