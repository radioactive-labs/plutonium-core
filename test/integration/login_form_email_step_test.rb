# frozen_string_literal: true

require "test_helper"

# An app can ask for the email first and the password on a second step
# (`skip_password_field_on_login?`). The password-visibility controller needs
# the password field and its checkbox, so the email-only step must not attach
# it: connecting without the checkbox raises in the browser.
class LoginFormEmailStepTest < ActionDispatch::IntegrationTest
  include IntegrationTestHelper

  test "the email-only step attaches no password visibility controller" do
    UserRodauthPlugin.define_method(:skip_password_field_on_login?) { true }

    get "/users/login"

    assert_response :success
    assert_select "input[name=password]", 0
    assert_select "[data-controller~=password-visibility]", 0
  ensure
    UserRodauthPlugin.remove_method(:skip_password_field_on_login?)
  end

  test "the password step attaches the controller with its checkbox" do
    get "/users/login"

    assert_select "form[data-controller~=password-visibility]" do
      assert_select "input[name=password][data-password-visibility-target=password]"
      assert_select "input[type=checkbox][data-password-visibility-target=checkbox]"
    end
  end
end
