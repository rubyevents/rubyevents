require "test_helper"

class Talks::WatchedTalksControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    @talk = talks(:one)
    @watched_talk = watched_talks(:one)
  end

  test "should update watched talk progress for authenticated user" do
    sign_in_as @user

    initial_progress = @watched_talk.progress_seconds
    new_progress = 150

    patch talk_watched_talk_path(@talk), params: {
      watched_talk: {progress_seconds: new_progress}
    }, as: :turbo_stream

    assert_response :no_content
    assert_equal new_progress, @watched_talk.reload.progress_seconds
    assert_not_equal initial_progress, @watched_talk.progress_seconds
  end

  test "marks the watched talk forms as modal targets so the playing state is sent" do
    sign_in_as @user

    get new_talk_watched_talk_path(@talk), headers: {"Turbo-Frame" => "modal"}

    assert_response :success
    assert_select "form[data-watched-talk-modal-target=form]"
    assert_select "button[data-watched-talk-modal-target]", false
  end
end
