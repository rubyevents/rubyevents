require "test_helper"

class SettingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:one)
    sign_in_as(@user)
  end

  test "an unchecked wrapped checkbox stores zero" do
    @user.update!(wrapped_public: Wrapped.current.year)

    patch settings_path, params: {user: {wrapped_public: "0"}}

    assert_redirected_to settings_path
    assert_equal 0, @user.reload.wrapped_public
    assert_not @user.wrapped_public?
  end

  test "a checked wrapped checkbox stores the current year" do
    patch settings_path, params: {user: {wrapped_public: Wrapped.current.year.to_s}}

    assert_redirected_to settings_path
    assert_equal Wrapped.current.year, @user.reload.wrapped_public
    assert @user.wrapped_public?
  end
end
