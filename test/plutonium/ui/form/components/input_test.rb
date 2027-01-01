# frozen_string_literal: true

require "test_helper"

# A decimal's to_s always has a fraction ("999999.0"), so without help a form
# that is shown again turns the 999999 somebody typed into 999999.0.
class Plutonium::UI::Form::Components::InputTest < ActiveSupport::TestCase
  class Payment < Plutonium::Resource::Interaction
    attribute :amount, :decimal
    attribute :rate, :float
    attribute :reference, :string
    attribute :count, :integer
  end

  def value_of(key, value, tag: :input_tag, **)
    form = Plutonium::UI::Form::Interaction.new(Payment.new(:view_context => nil, key => value))
    form.field(key).public_send(tag, **).send(:attributes)[:value]
  end

  test "a whole decimal is written without a fraction" do
    assert_equal "999999", value_of(:amount, "999999")
    assert_equal "1000", value_of(:amount, BigDecimal(1000))
    assert_equal "-20", value_of(:amount, "-20")
    assert_equal "0", value_of(:amount, "0")
  end

  test "a whole float is too" do
    assert_equal "5", value_of(:rate, "5")
  end

  test "a fraction is kept" do
    assert_equal "6.5", value_of(:amount, "6.50")
    assert_equal "0.0001", value_of(:amount, "0.0001")
    assert_equal "100.05", value_of(:amount, "100.05")
    assert_equal "2.25", value_of(:rate, "2.25")
  end

  test "whichever input shows the decimal" do
    %i[number_tag decimal_tag currency_tag string_tag].each do |tag|
      assert_equal "1200", value_of(:amount, "1200", tag:), tag
    end
    assert_equal "1200", value_of(:amount, "1200", type: :hidden)
  end

  test "text that only looks like one is left as it is" do
    assert_equal "2.0", value_of(:reference, "2.0")
  end

  test "integers and blanks are unchanged" do
    assert_equal "7", value_of(:count, "7")
    assert_equal "", value_of(:amount, nil).to_s
  end
end
