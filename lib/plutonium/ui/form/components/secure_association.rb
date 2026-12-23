# frozen_string_literal: true

module Plutonium
  module UI
    module Form
      module Components
        class SecureAssociation < Phlexi::Form::Components::AssociationBase
          include Plutonium::UI::Component::Methods
          include Plutonium::UI::Form::Concerns::TypeaheadAttributes

          DEFAULT_CHOICE_LIMIT = Plutonium::UI::Form::Components::ResourceSelect::DEFAULT_CHOICE_LIMIT

          def view_template
            div(class: "flex items-center space-x-1") do
              super
              render_add_button
            end
          end

          protected

          delegate :association_reflection, to: :field

          def render_add_button
            return if @add_action == false

            # Two stacking levels are supported (primary + secondary modal).
            # Hide the "+" entirely once we're already inside the secondary —
            # there's no tertiary frame to escalate to.
            return if in_secondary_modal?

            url, turbo_frame = add_url_and_frame
            return unless url

            # When the parent form is already inside the primary modal,
            # route the "+" to the secondary frame so the stacked dialog
            # opens on top of the original form rather than replacing it.
            # The crud controller mirrors this on success — closing the
            # secondary modal and reloading the primary so the association
            # select picks up the new record.
            if turbo_frame == Plutonium::REMOTE_MODAL_FRAME && in_modal?
              turbo_frame = Plutonium::REMOTE_MODAL_SECONDARY_FRAME
            end

            attrs = {
              href: url,
              class: "inline-flex items-center justify-center w-9 h-9 shrink-0 bg-[var(--pu-surface-alt)] hover:bg-[var(--pu-border)] border border-[var(--pu-border)] rounded-[var(--pu-radius-md)] focus:ring-2 focus:ring-[var(--pu-border)] focus:outline-none text-[var(--pu-text-muted)] hover:text-[var(--pu-text)] transition-colors"
            }
            attrs[:data] = {turbo_frame: turbo_frame} if turbo_frame

            a(**attrs) do
              render Phlex::TablerIcons::Plus.new(class: "w-4 h-4")
            end
          end

          # Resolves the destination for the inline "+" button alongside
          # the association select. We go through the target resource's
          # `:new` action (rather than building a URL by hand) so the
          # button inherits whatever modal/slideover frame the target
          # resource is configured for — same path table/grid use for
          # their own "New" button. A custom string `add_action:` skips
          # the frame lookup since we can't infer the target's modal
          # mode from an arbitrary URL.
          def add_url_and_frame
            klass = association_reflection.klass

            if @add_action.is_a?(String)
              return [with_return_to(@add_action), nil] if @skip_authorization || allowed_to?(:create?, klass)
              return
            end

            return unless registered_resources.include?(klass)
            target_definition = resource_definition(klass)
            action = target_definition.defined_actions[:new]
            return unless action
            return unless @skip_authorization || action.permitted_by?(policy_for(record: klass))

            url = route_options_to_url(action.route_options, klass)
            [with_return_to(url), action.turbo_frame(target_definition)]
          end

          def with_return_to(url)
            uri = URI(url)
            params = Rack::Utils.parse_nested_query(uri.query)
            params["return_to"] = request.original_url
            uri.query = params.to_query
            uri.to_s
          end

          # Capped at `choice_limit`, plus the records the field holds now:
          # one past the cap or outside the viewer's scope would otherwise not
          # render, and saving the form would drop it (a select falls back to
          # its blank option, an unrendered checkbox is not submitted).
          def choices
            @choices ||= begin
              collection = @raw_choices || authorized_relation
              if collection.is_a?(ActiveRecord::Relation)
                limited = @choice_limit ? collection.limit(@choice_limit) : collection
                collection = (limited.to_a + kept_records(collection)).uniq
              end
              build_choice_mapper(collection)
            end
          end

          # The records the field holds that it may go on holding: those the
          # record stores, and any other only if `relation` offers it.
          def kept_records(relation)
            assigned = current_records - stored_records
            assigned = assigned.any? ? relation.where(id: assigned.map(&:id)).to_a : []
            stored_records + assigned
          end

          def current_records
            Array(field.object.public_send(association_reflection.name)).select(&:persisted?)
          end

          # What the record stores, as opposed to what it holds in memory.
          # Keeping a stored record is not a new grant, even outside the
          # viewer's scope. A record that is only assigned is not stored: the
          # controller pre-assigns submitted attributes (a foreign key, a
          # `<name>_sgid` or `<name>_ids` writer) onto the record it extracts
          # params with, so condition procs can read them.
          def stored_records
            @stored_records ||= begin
              object = field.object
              records = if association_reflection.belongs_to?
                stored_belongs_to(object)
              elsif object.persisted?
                object.public_send(association_reflection.name)
              end
              Array(records).select(&:persisted?)
            end
          end

          # The in-memory target while the keys are as stored, or else the
          # record the stored keys point at.
          def stored_belongs_to(object)
            reflection = association_reflection
            keys = [reflection.foreign_key.to_s]
            keys << reflection.foreign_type.to_s if reflection.polymorphic?
            return object.public_send(reflection.name) if keys.none? { |key| object.attribute_changed?(key) }

            id = object.attribute_in_database(keys.first)
            return if id.nil?

            klass = reflection.polymorphic? ? object.attribute_in_database(keys.last)&.safe_constantize : reflection.klass
            klass&.find_by(reflection.association_primary_key(klass) => id)
          end

          # Builds the authorized association relation. Shared by `choices`
          # (which then applies `choice_limit`) and `normalize_simple_input`
          # (which validates against the full set so typeahead picks beyond
          # the rendered subset still survive submit).
          def authorized_relation
            klass = association_reflection.klass
            relation = choices_from_association(klass)
            return relation if @skip_authorization
            authorized_resource_scope(klass, relation: relation)
          end

          # AssociationBase#build_attributes already calls
          # build_association_attributes. Calling it here too ran it twice, and
          # the second pass re-read the keys the first had deleted, silently
          # dropping `skip_authorization:` and `add_action:`.
          def build_attributes
            super
            # Stash; the URL helper needs view_context which only exists
            # once we're rendering.
            @typeahead_option = attributes.delete(:typeahead)
          end

          def before_template
            super
            configure_typeahead_attributes!(@typeahead_option)
          end

          def build_association_attributes
            @skip_authorization = attributes.delete(:skip_authorization)
            @add_action = attributes.delete(:add_action)
            @choice_limit = attributes.fetch(:choice_limit) { DEFAULT_CHOICE_LIMIT }
            attributes.delete(:choice_limit)

            attributes.fetch(:value_method) { attributes[:value_method] = :to_signed_global_id }

            case association_reflection.macro
            when :belongs_to, :has_one
              build_singluar_association_attributes
            when :has_many, :has_and_belongs_to_many
              build_collection_association_attributes
            end
          end

          private

          # Polymorphic reflections raise NameError on #klass — they
          # have no single target class to search, so opt out.
          def typeahead_target_class
            return nil unless association_reflection
            return nil if association_reflection.respond_to?(:polymorphic?) && association_reflection.polymorphic?
            association_reflection.klass
          end

          def typeahead_kind_and_name(_typeahead_option)
            [:input, association_reflection.name]
          end

          def build_singluar_association_attributes
            attributes.fetch(:input_param) { attributes[:input_param] = :"#{association_reflection.name}_sgid" }
          end

          def build_collection_association_attributes
            attributes.fetch(:input_param) { attributes[:input_param] = :"#{association_reflection.name.to_s.singularize}_sgids" }
            attributes[:multiple] = true
          end

          # Validates a submitted SGID against the authorized association scope
          # (not against `choices`, which is capped at `choice_limit` and may
          # not include records reachable via typeahead). For explicit
          # `@raw_choices`, fall back to membership in the rendered list.
          def normalize_simple_input(input_value)
            # An explicit blank (the select's blank option, a "None" radio)
            # clears a singular association: "" survives resource_params'
            # `compact` and `<name>_sgid = ""` locates nil. A field that was not
            # submitted arrives as nil and is left alone.
            return "" if input_value == "" && !attributes[:multiple]

            sgid = SignedGlobalID.parse(input_value.presence)
            return nil unless sgid
            return sgid if stored_records.map(&:to_global_id).include?(sgid)

            if @raw_choices
              @signed_global_ids ||= choices.values.map { |choice| SignedGlobalID.parse(choice) }
              return @signed_global_ids.include?(sgid) ? sgid : nil
            end

            return nil unless sgid.model_class <= association_reflection.klass
            authorized_relation.exists?(id: sgid.model_id) ? sgid : nil
          rescue
            nil
          end

          # Compared as URI strings: URI objects don't match by value in a Set.
          def selected?(option)
            selected_gids.include?(SignedGlobalID.parse(option)&.uri&.to_s)
          end

          def selected_gids
            @selected_gids ||= Array(attributes[:multiple] ? collection_field_value : singular_field_value)
              .compact.to_set { |sgid| sgid.uri.to_s }
          end

          def singular_field_value
            @singular_field_value ||= field.object.send :"#{association_reflection.name}_sgid"
          end

          def collection_field_value
            @collection_field_value ||= field.object.send :"#{association_reflection.name.to_s.singularize}_sgids"
          end
        end
      end
    end
  end
end
