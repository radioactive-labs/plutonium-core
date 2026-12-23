# frozen_string_literal: true

require "test_helper"
require "plutonium/testing"

# A secure association input accepts a submitted record when it is in the
# viewer's authorized scope, or when the record already holds it (keeping a
# value is not a new grant). "Already holds" must mean the stored value. The
# controller pre-assigns submitted attributes (foreign keys, `<name>_sgid`
# writers) onto the record it renders for param extraction, so condition
# procs see submitted siblings; that pre-assignment must not count as holding.
#
# In org_portal the User scope is the viewer alone, so any other user is out
# of scope for a product's `user` input.
class OrgPortal::SecureAssociationHeldValueTest < ActionDispatch::IntegrationTest
  include IntegrationTestHelper
  include Plutonium::Testing::AuthHelpers

  setup do
    @org = create_organization!
    @user = create_user!
    create_membership!(organization: @org, user: @user)
    @other = create_user!
    @category = create_category!
    create_product!(category: @category, user: @user, organization: @org)
    login_as(@user, portal: :user)
  end

  def prefix = "/org/#{@org.to_param}"

  def product_params(**overrides)
    {
      name: "Held Value Test",
      category: @category.to_sgid.to_s,
      user: @user.to_sgid.to_s,
      organization: @org.to_sgid.to_s,
      price_cents: 1999
    }.merge(overrides)
  end

  test "create rejects an out-of-scope record submitted with its raw foreign key" do
    assert_no_difference -> { Catalog::Product.where(user: @other).count } do
      post "#{prefix}/catalog/products",
        params: {catalog_product: product_params(user: @other.to_sgid.to_s, user_id: @other.id)}
    end
  end

  test "create rejects an out-of-scope record submitted with its sgid writer" do
    assert_no_difference -> { Catalog::Product.where(user: @other).count } do
      post "#{prefix}/catalog/products",
        params: {catalog_product: product_params(user: @other.to_sgid.to_s, user_sgid: @other.to_sgid.to_s)}
    end
  end

  test "a rejected out-of-scope record is not rendered as a choice" do
    post "#{prefix}/catalog/products",
      params: {catalog_product: product_params(user: @other.to_sgid.to_s, user_id: @other.id)}

    assert_response :unprocessable_entity
    refute_includes response.body, @other.to_label
  end

  test "update rejects an out-of-scope record submitted with its raw foreign key" do
    product = create_product!(category: @category, user: @user, organization: @org)

    patch "#{prefix}/catalog/products/#{product.id}",
      params: {catalog_product: {name: "Renamed", user: @other.to_sgid.to_s, user_id: @other.id}}

    assert_equal @user, product.reload.user
  end

  test "update keeps an out-of-scope record the product already holds" do
    product = create_product!(category: @category, user: @other, organization: @org)

    patch "#{prefix}/catalog/products/#{product.id}",
      params: {catalog_product: {name: "Renamed", user: @other.to_sgid.to_s}}

    assert_response :redirect
    product.reload
    assert_equal "Renamed", product.name
    assert_equal @other, product.user
  end

  test "edit renders an out-of-scope record the product already holds" do
    product = create_product!(category: @category, user: @other, organization: @org)

    get "#{prefix}/catalog/products/#{product.id}/edit"

    assert_response :success
    assert_includes response.body, @other.to_label
  end
end
