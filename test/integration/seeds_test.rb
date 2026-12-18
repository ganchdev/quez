# frozen_string_literal: true

require "test_helper"

class SeedsTest < ActiveSupport::TestCase

  test "seeds skip production without exiting or touching data" do
    Rails.stubs(:env).returns(ActiveSupport::EnvironmentInquirer.new("production"))

    assert_no_difference(["Quiz.count", "Question.count", "Answer.count"]) do
      assert_output(nil, /Production seeds not available/) do
        load Rails.root.join("db/seeds.rb")
      end
    end
  end

end
