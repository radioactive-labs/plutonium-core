# frozen_string_literal: true

module Plutonium
  module UI
    module Form
      module Components
        # The plain input: text, number, hidden and so on.
        #
        # A whole decimal or float is written the way it is typed: 999999, where
        # Ruby's to_s gives "999999.0". Otherwise a form that comes back with an
        # error, or opens on a saved decimal, changes what was entered.
        class Input < Phlexi::Form::Components::Input
          protected

          def build_attributes
            super

            case field.value
            when BigDecimal, Float
              attributes[:value] = attributes[:value].delete_suffix(".0")
            end
          end
        end
      end
    end
  end
end
