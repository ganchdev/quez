# frozen_string_literal: true

require "test_helper"

class AuthControllerTest < ActionDispatch::IntegrationTest

  test "login page is reachable without a session" do
    get auth_path

    assert_response :success
  end

  test "protected pages redirect to login without a session" do
    get root_path

    assert_redirected_to auth_path
  end

  test "a callback without OmniAuth data redirects back to sign in" do
    get "/auth/unknown/callback"

    assert_redirected_to auth_path
    assert_equal "Authentication failed. Please try again.", flash[:alert]
  end

  test "logout is a DELETE that ends the session" do
    user = users(:one)
    session = user.sessions.create!
    Current.stubs(:session).returns(session)
    set_current_user(user)

    assert_difference("Session.count", -1) do
      delete logout_path
    end

    assert_redirected_to auth_path
    assert_response :see_other
  end

end
