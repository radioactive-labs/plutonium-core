# frozen_string_literal: true

module Plutonium
  module UI
    module Form
      class Base < Phlexi::Form::Base
        include Plutonium::UI::Component::Behaviour

        class Builder < Builder
          include Phlexi::Field::Common::Tokens
          include Plutonium::UI::Form::Options::InferredTypes
          include Plutonium::UI::Component::ResolvesTags

          # Consume `:as` here so it doesn't land in Phlexi's `@options` —
          # `:as` is a Plutonium-internal concept (it picks the tag method),
          # not a Phlexi field option.
          def initialize(*args, as: nil, **kwargs, &block)
            @as = as
            super(*args, **kwargs, &block)
          end

          attr_reader :as

          def hidden?
            as.to_s == "hidden"
          end

          # Hidden fields (`form.field(name, as: :hidden)`) skip the label /
          # hint / error chrome and render inside a `<div hidden>` so they're
          # also excluded from CSS Grid / Flex layout.
          def wrapped(**, &)
            return Plutonium::UI::Form::Components::HiddenWrapper.new(self, &) if hidden?
            super
          end

          # Every plain input (string, number, hidden, ...) renders through here.
          # See {Components::Input}.
          def input_tag(theme: :input, **, &)
            create_component(Components::Input, theme, **, &)
          end

          def textarea_tag(**attributes, &)
            attributes[:data_controller] = tokens(attributes[:data_controller], "textarea-autogrow")
            super
          end

          def easymde_tag(**, &)
            create_component(Plutonium::UI::Form::Components::Easymde, :easymde, **, &)
          end
          alias_method :markdown_tag, :easymde_tag

          # Action Text editor (Trix, or Lexxy when installed). See {Components::RichText}.
          def rich_text_tag(**, &)
            create_component(Components::RichText, :rich_text, **, &)
          end

          def toggle_tag(**, &)
            create_component(Plutonium::UI::Form::Components::Toggle, :toggle, **, &)
          end
          alias_method :switch_tag, :toggle_tag

          # Password / secret input that never renders the stored value.
          # Routed to here for both explicit `as: :password` and every field
          # inferred as a password (see Options::InferredTypes#infer_field_component).
          def password_tag(**, &)
            create_component(Components::Password, :password, **, &)
          end
          alias_method :secret_tag, :password_tag

          def slim_select_tag(**attributes, &)
            attributes[:data_controller] = tokens(attributes[:data_controller], "slim-select")
            select_tag(**attributes, required: false, class!: "", &)
          end

          # Chip input for array values. See {Components::List}.
          def list_tag(**attributes, &)
            attributes[:data_controller] = tokens(attributes[:data_controller], "slim-select")
            create_component(Components::List, :select, required: false, class!: "", **attributes, &)
          end

          # Chip input for a no_fly_list `has_tags` context. See {Components::Tags}.
          def tags_tag(**attributes, &)
            attributes[:data_controller] = tokens(attributes[:data_controller], "slim-select")
            create_component(Components::Tags, :select, required: false, class!: "", **attributes, &)
          end

          # Star picker. See {Components::Rating}.
          def rating_tag(**, &)
            create_component(Components::Rating, :rating, **, &)
          end

          def flatpickr_tag(**, &)
            create_component(Components::Flatpickr, :flatpickr, **, &)
          end

          # Money input: a number field with an optional currency-unit prefix.
          # See {Components::Currency} for how the unit resolves.
          def currency_tag(**, &)
            create_component(Components::Currency, :currency, **, &)
          end

          def int_tel_input_tag(**, &)
            create_component(Components::IntlTelInput, :int_tel_input, **, &)
          end
          alias_method :phone_tag, :int_tel_input_tag

          def uppy_tag(**, &)
            create_component(Components::Uppy, :uppy, **, &)
          end
          # Every file alias renders through Uppy. The list itself lives with the
          # other `as:` semantics in {Plutonium::Definition::InputAliases}, which
          # is also where non-view callers (controller, wizard, generators) ask
          # whether an `as:` is an attachment — so the two never drift.
          (Plutonium::Definition::InputAliases::FILE_INPUT_TYPES - [:uppy]).each do |name|
            alias_method :"#{name}_tag", :uppy_tag
          end

          def binary_tag(**, &)
            create_component(Components::Binary, :file, **, &)
          end

          def key_value_store_tag(**, &)
            create_component(Components::KeyValueStore, :key_value_store, **, &)
          end

          def json_input_tag(**, &)
            create_component(Components::Json, :json, **, &)
          end

          def resource_select_tag(**attributes, &)
            attributes[:data_controller] = tokens(attributes[:data_controller], "slim-select")
            # class!: "" clears the underlying <select>'s themed classes
            # (pu-input etc.) — the visible element is slim-select's
            # generated .ss-main, so leaving Tailwind input chrome on the
            # native select can leak into chip layout (e.g. forcing
            # flex-direction: column or w-full on multi-mode chips).
            create_component(Components::ResourceSelect, :select, class!: "", **attributes, &)
          end

          def secure_association_tag(**attributes, &)
            attributes[:data_controller] = tokens(attributes[:data_controller], "slim-select") # TODO: put this behind a config
            create_component(Components::SecureAssociation, :association, **attributes, &)
          end
          # preserve original methods with prefix
          alias_method :basic_belongs_to_tag, :belongs_to_tag
          alias_method :basic_has_many_tag, :has_many_tag
          alias_method :basic_has_one_tag, :has_one_tag
          # use new methods as defaults
          alias_method :belongs_to_tag, :secure_association_tag
          alias_method :has_many_tag, :secure_association_tag
          alias_method :has_one_tag, :secure_association_tag
          # phlexi bound this to ITS has_many_tag at definition time, so it
          # has to be re-pointed explicitly or habtm skips the policy scope.
          alias_method :has_and_belongs_to_many_tag, :secure_association_tag

          # List-style variants of the association input: one control per
          # authorized record instead of a slim-select. Same policy scoping,
          # SGID validation and inline "+" add button.
          def secure_association_checkboxes_tag(**, &)
            create_component(Components::SecureAssociationCheckboxes, :association_checkboxes, **, &)
          end
          alias_method :association_checkboxes_tag, :secure_association_checkboxes_tag

          def secure_association_toggles_tag(**, &)
            create_component(Components::SecureAssociationToggles, :association_toggles, **, &)
          end
          alias_method :association_toggles_tag, :secure_association_toggles_tag
          alias_method :association_switches_tag, :secure_association_toggles_tag

          def secure_association_radio_buttons_tag(**, &)
            create_component(Components::SecureAssociationRadioButtons, :association_radio_buttons, **, &)
          end
          alias_method :association_radio_buttons_tag, :secure_association_radio_buttons_tag
          alias_method :association_radios_tag, :secure_association_radio_buttons_tag

          def secure_polymorphic_association_tag(**attributes, &)
            attributes[:data_controller] = tokens(attributes[:data_controller], "slim-select") # TODO: put this behind a config
            create_component(Components::SecurePolymorphicAssociation, :polymorphic_association, **attributes, &)
          end
          # preserve original methods with prefix
          alias_method :basic_polymorphic_belongs_to_tag, :polymorphic_belongs_to_tag
          # use new methods as defaults
          alias_method :polymorphic_belongs_to_tag, :secure_polymorphic_association_tag

          # Type aliases for common column types that map to different input types
          alias_method :integer_tag, :number_tag
          alias_method :float_tag, :number_tag
          alias_method :decimal_tag, :number_tag
          alias_method :text_tag, :textarea_tag
          alias_method :datetime_tag, :flatpickr_tag
          alias_method :date_tag, :flatpickr_tag
          alias_method :time_tag, :flatpickr_tag
          alias_method :json_tag, :json_input_tag
          alias_method :jsonb_tag, :json_input_tag
          alias_method :hstore_tag, :key_value_store_tag
          alias_method :key_value_tag, :key_value_store_tag
          alias_method :association_tag, :secure_association_tag
        end

        private

        def render_actions
          input name: "return_to", value: request.params[:return_to], type: :hidden, hidden: true

          actions_wrapper {
            render submit_button
          }
        end

        def fields_wrapper(&)
          div(class: themed(:fields_wrapper, nil)) {
            yield
          }
        end

        def actions_wrapper(&)
          div(class: themed(:actions_wrapper, nil)) {
            yield
          }
        end

        def form_action
          return @form_action unless object.present? && @form_action != false && view_context.present?

          @form_action ||= url_for(object, action: object.new_record? ? :create : :update)
        end

        def initialize_attributes
          super

          # Only fall back to :resource_form when the caller didn't already
          # name the form. Phlexi moves an explicit `attributes[:id]` onto
          # `@dom_id` before this runs, so a blind `||=` here would clobber
          # things like the filter slideover's `id: "filter-form"` —
          # producing two `<form id="resource-form">` on the page and
          # silently breaking the modal pre_submit re-render (Turbo's
          # `getElementById` finds the filter form first).
          attributes[:id] ||= "resource-form" if @dom_id.nil?
          attributes["data-controller"] = form_data_controller
        end

        # `dirty-form-guard` is attached unconditionally — it is inert until it has
        # something to guard: a modal (Esc/close/cancel) or a control marked
        # `data-dirty-form-guard-leave` posting without this form's fields. With
        # neither it never prompts. Branching on `in_modal?` here would fail: Phlex
        # forbids view-context access before rendering begins.
        def form_data_controller
          "form dirty-form-guard"
        end

        # Scope the form id to the current turbo frame at render time (we
        # can't do this in `initialize_attributes` — Phlex hasn't started
        # rendering yet, so `view_context` and the request headers aren't
        # accessible). Primary and secondary modals can each host a form
        # without colliding on document-level turbo-stream `replace target=`
        # lookups. See Helpers::TurboHelper#turbo_scoped_dom_id.
        #
        # Also force-replace the id (Phlexi's `mix` would otherwise prepend
        # `@namespace.dom_id`, producing space-separated ids like
        # "q filter-form" which break document.getElementById lookups).
        def form_attributes
          attrs = super
          attrs[:id] = turbo_scoped_dom_id(attributes[:id]) if attributes[:id]
          attrs
        end
      end
    end
  end
end
