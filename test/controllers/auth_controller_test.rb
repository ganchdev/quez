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

end
