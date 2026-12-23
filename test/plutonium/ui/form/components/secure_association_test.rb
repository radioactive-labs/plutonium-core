# frozen_string_literal: true

require "test_helper"

class Plutonium::UI::Form::Components::SecureAssociationTest < Minitest::Test
  def test_add_url_returns_nil_when_association_class_not_registered
    component = build_component(
      registered_resources: [],
      skip_authorization: true
    )

    assert_nil component.send(:add_url_and_frame)
  end

  def test_add_url_generates_url_when_association_class_is_registered
    component = build_component(
      registered_resources: [DummyUser],
      skip_authorization: true,
      resource_url: "/users/new"
    )

    url, frame = component.send(:add_url_and_frame)

    assert_includes url, "/users/new"
    assert_includes url, "return_to="
    assert_equal "remote_modal", frame
  end

  def test_add_url_returns_nil_when_not_authorized
    component = build_component(
      registered_resources: [DummyUser],
      skip_authorization: false,
      allowed: false
    )

    assert_nil component.send(:add_url_and_frame)
  end

  def test_add_url_uses_custom_add_action_regardless_of_registration
    component = build_component(
      registered_resources: [],
      skip_authorization: true,
      add_action: "/custom/create"
    )

    url, frame = component.send(:add_url_and_frame)

    assert_includes url, "/custom/create"
    assert_includes url, "return_to="
    assert_nil frame
  end

  def test_choices_uses_raw_choices_when_provided
    user_choices = [["Alice", "1"], ["Bob", "2"]]
    component = build_component(
      skip_authorization: true,
      raw_choices: user_choices
    )

    mapper = component.send(:choices)

    assert_equal user_choices, mapper.instance_variable_get(:@collection)
  end

  def test_choices_falls_back_to_association_scope_when_no_raw_choices
    relation = Object.new
    component = build_component(
      skip_authorization: true,
      association_scope: relation
    )

    mapper = component.send(:choices)

    assert_equal relation, mapper.instance_variable_get(:@collection)
  end

  def test_normalize_simple_input_accepts_sgid_in_relation_even_when_outside_rendered_choices
    in_scope = User.create!(email: "in-scope-#{SecureRandom.hex(4)}@example.com", password: "password123")
    # `choices` is capped at choice_limit; this validates against the full
    # scoped relation, which is the typeahead-correct behavior.
    relation = User.where(id: in_scope.id)
    component = build_normalize_component(relation: relation)

    sgid_str = in_scope.to_signed_global_id.to_s
    result = component.send(:normalize_simple_input, sgid_str)
    assert_equal SignedGlobalID.parse(sgid_str), result
  end

  def test_normalize_simple_input_rejects_sgid_not_in_relation
    in_scope = User.create!(email: "in-#{SecureRandom.hex(4)}@example.com", password: "password123")
    out_of_scope = User.create!(email: "out-#{SecureRandom.hex(4)}@example.com", password: "password123")
    relation = User.where(id: in_scope.id)
    component = build_normalize_component(relation: relation)

    assert_nil component.send(:normalize_simple_input, out_of_scope.to_signed_global_id.to_s)
  end

  # Keeping the value the field already holds is not a new grant, so it
  # survives a save even when the viewer's scope no longer reaches it.
  def test_normalize_simple_input_accepts_the_current_record_outside_the_scope
    in_scope = create_user!("in")
    current = create_user!("cur")
    sink = KitchenSink.create!(name: "held", organization: create_organization!, user: current)
    component = build_normalize_component(relation: User.where(id: in_scope.id), object: sink)

    assert_equal current.to_signed_global_id, component.send(:normalize_simple_input, current.to_signed_global_id.to_s)
  end

  # The controller pre-assigns submitted attributes onto the record it
  # extracts with, so condition procs see them. A submitted foreign key is
  # not a value the record holds.
  def test_normalize_simple_input_rejects_a_record_assigned_through_its_foreign_key
    in_scope = create_user!("in")
    forged = create_user!("forged")
    sink = KitchenSink.new(user_id: forged.id)
    component = build_normalize_component(relation: User.where(id: in_scope.id), object: sink)

    assert_nil component.send(:normalize_simple_input, forged.to_signed_global_id.to_s)
  end

  def test_normalize_simple_input_rejects_a_record_assigned_through_its_sgid_writer
    in_scope = create_user!("in")
    forged = create_user!("forged")
    sink = KitchenSink.new(user_sgid: forged.to_signed_global_id.to_s)
    component = build_normalize_component(relation: User.where(id: in_scope.id), object: sink)

    assert_nil component.send(:normalize_simple_input, forged.to_signed_global_id.to_s)
  end

  # On a stored record the in-memory foreign key may differ from the stored
  # one: the stored record is still held, the assigned one is not.
  def test_normalize_simple_input_holds_the_stored_record_not_the_assigned_one
    in_scope = create_user!("in")
    stored = create_user!("stored")
    forged = create_user!("forged")
    sink = KitchenSink.create!(name: "held", organization: create_organization!, user: stored)
    sink.user_id = forged.id
    component = build_normalize_component(relation: User.where(id: in_scope.id), object: sink)

    assert_nil component.send(:normalize_simple_input, forged.to_signed_global_id.to_s)
    assert_equal stored.to_signed_global_id, component.send(:normalize_simple_input, stored.to_signed_global_id.to_s)
  end

  def test_choices_leave_out_an_assigned_record_outside_the_scope
    in_scope = create_user!("in")
    forged = create_user!("forged")
    sink = KitchenSink.new(user_id: forged.id)
    component = build_normalize_component(relation: User.where(id: in_scope.id), object: sink)

    assert_equal [in_scope], choice_records(component)
  end

  def test_choices_keep_the_stored_record_outside_the_scope
    in_scope = create_user!("in")
    stored = create_user!("stored")
    sink = KitchenSink.create!(name: "held", organization: create_organization!, user: stored)
    component = build_normalize_component(relation: User.where(id: in_scope.id), object: sink)

    assert_equal [in_scope, stored], choice_records(component)
  end

  # A pick beyond choice_limit (typeahead) is in scope: a re-rendered form
  # still lists it.
  def test_choices_keep_an_assigned_record_in_the_scope_beyond_the_limit
    first = create_user!("first")
    picked = create_user!("picked")
    sink = KitchenSink.new(user: picked)
    component = build_normalize_component(relation: User.where(id: [first.id, picked.id]).order(:id), object: sink)
    component.instance_variable_set(:@choice_limit, 1)

    assert_equal [first, picked], choice_records(component)
  end

  # Collections: `<name>_ids=` and `<name>_sgids=` are pre-assigned the same way.
  def test_normalize_simple_input_rejects_collection_records_assigned_through_ids
    in_scope = create_organization!
    forged = create_organization!
    user = User.new(organization_ids: [forged.id])
    component = build_collection_component(user, relation: Organization.where(id: in_scope.id))

    assert_nil component.send(:normalize_simple_input, forged.to_signed_global_id.to_s)
  end

  def test_normalize_simple_input_rejects_collection_records_assigned_through_sgids
    in_scope = create_organization!
    forged = create_organization!
    user = User.new(organization_sgids: [forged.to_signed_global_id.to_s])
    component = build_collection_component(user, relation: Organization.where(id: in_scope.id))

    assert_nil component.send(:normalize_simple_input, forged.to_signed_global_id.to_s)
  end

  def test_normalize_simple_input_keeps_stored_collection_records_outside_the_scope
    in_scope = create_organization!
    stored = create_organization!
    user = create_user!("member")
    user.organizations << stored
    component = build_collection_component(user.reload, relation: Organization.where(id: in_scope.id))

    assert_equal stored.to_signed_global_id, component.send(:normalize_simple_input, stored.to_signed_global_id.to_s)
  end

  def test_normalize_simple_input_rejects_sgid_for_wrong_class
    org = Organization.create!(name: "org-#{SecureRandom.hex(4)}")
    component = build_normalize_component(relation: User.all)

    assert_nil component.send(:normalize_simple_input, org.to_signed_global_id.to_s)
  end

  # An SGID whose model class has since been removed still parses (signature
  # stays valid indefinitely) but `sgid.model_class` raises NameError. Must
  # return nil instead of crashing the request with a 500.
  def test_normalize_simple_input_rejects_sgid_for_removed_class
    temp_class = Class.new(ApplicationRecord) { self.table_name = "users" }
    Object.const_set(:TempRemovedModel, temp_class)
    user = User.create!(email: "removed-#{SecureRandom.hex(4)}@example.com", password: "password123")
    sgid = temp_class.new(id: user.id).to_signed_global_id.to_s
    Object.send(:remove_const, :TempRemovedModel)

    component = build_normalize_component(relation: User.all)

    assert_nil component.send(:normalize_simple_input, sgid)
  end

  def test_normalize_simple_input_rejects_non_sgid_input
    component = build_normalize_component(relation: User.all)

    # A blank clears a singular association: test_a_blank_select_clears_a_singular_association.
    assert_nil component.send(:normalize_simple_input, "not-an-sgid")
    assert_nil component.send(:normalize_simple_input, nil)
  end

  def test_normalize_simple_input_validates_against_rendered_list_when_raw_choices_provided
    permitted = User.create!(email: "perm-#{SecureRandom.hex(4)}@example.com", password: "password123")
    rejected = User.create!(email: "rej-#{SecureRandom.hex(4)}@example.com", password: "password123")
    permitted_sgid = permitted.to_signed_global_id.to_s

    component = build_normalize_component(relation: nil, raw_choices: [permitted_sgid])
    component.define_singleton_method(:choices) { Struct.new(:values).new([permitted_sgid]) }

    assert_equal SignedGlobalID.parse(permitted_sgid), component.send(:normalize_simple_input, permitted_sgid)
    assert_nil component.send(:normalize_simple_input, rejected.to_signed_global_id.to_s)
  end

  # AssociationBase#build_attributes already runs build_association_attributes;
  # running it a second time re-read the deleted keys and dropped both options.
  def test_skip_authorization_and_add_action_survive_build
    component = Plutonium::UI::Form::Base.new(KitchenSink.new).field(:user)
      .component_for(:belongs_to, skip_authorization: true, add_action: false)

    assert_equal true, component.instance_variable_get(:@skip_authorization)
    assert_equal false, component.instance_variable_get(:@add_action)
  end

  # The select's blank option posts "", which has to survive resource_params'
  # `compact` to clear the association.
  def test_a_blank_select_clears_a_singular_association
    component = Plutonium::UI::Form::Base.new(KitchenSink.new).field(:user)
      .component_for(:belongs_to, skip_authorization: true, add_action: false)

    assert_equal({user_sgid: ""}, component.extract_input({user: ""}))
    assert_equal({user_sgid: nil}, component.extract_input({}))
  end

  private

  # A real `user` field (belongs_to User) on a KitchenSink, with the
  # association scope stubbed to `relation`.
  def build_normalize_component(relation:, raw_choices: nil, object: KitchenSink.new)
    component = Plutonium::UI::Form::Base.new(object).field(:user)
      .component_for(:belongs_to, skip_authorization: true, add_action: false)
    component.instance_variable_set(:@raw_choices, raw_choices)
    component.define_singleton_method(:choices_from_association) { |_| relation } if relation
    component
  end

  def build_collection_component(user, relation:)
    component = Plutonium::UI::Form::Base.new(user).field(:organizations)
      .component_for(:has_many, skip_authorization: true, add_action: false)
    component.define_singleton_method(:choices_from_association) { |_| relation }
    component
  end

  def choice_records(component)
    component.send(:choices).instance_variable_get(:@collection)
  end

  def create_user!(prefix)
    User.create!(email: "#{prefix}-#{SecureRandom.hex(4)}@example.com", password: "password123")
  end

  def create_organization!
    Organization.create!(name: "org-#{SecureRandom.hex(4)}")
  end

  def build_component(registered_resources: [], skip_authorization: false, allowed: true, resource_url: nil, add_action: nil, raw_choices: nil, association_scope: nil)
    component = Plutonium::UI::Form::Components::SecureAssociation.allocate

    # Set instance variables that would normally be set by build_attributes
    component.instance_variable_set(:@skip_authorization, skip_authorization)
    component.instance_variable_set(:@add_action, add_action)
    component.instance_variable_set(:@raw_choices, raw_choices)

    # Stub the dependencies
    reflection = Struct.new(:klass, :macro, :name).new(DummyUser, :belongs_to, :user)
    field_stub = Struct.new(:association_reflection).new(reflection)
    request_stub = Struct.new(:original_url).new("http://localhost:3000/teams/new")

    component.define_singleton_method(:field) { field_stub }
    component.define_singleton_method(:registered_resources) { registered_resources }
    component.define_singleton_method(:request) { request_stub }

    action = Struct.new(:route_options, :name) do
      def permitted_by?(policy)
        policy.allowed_to?(:"#{name}?")
      end

      def turbo_frame(_definition) = "remote_modal"
    end.new(:new_route, :new)
    definition = Struct.new(:defined_actions, :modal_mode).new({new: action}, :slideover)
    component.define_singleton_method(:resource_definition) { |_klass| definition }
    component.define_singleton_method(:route_options_to_url) { |_ro, _subject| resource_url || "/users/new" }

    if association_scope
      component.define_singleton_method(:choices_from_association) { |_klass| association_scope }
    end

    component.define_singleton_method(:allowed_to?) { |*_args, **_kwargs| allowed }
    component.define_singleton_method(:in_modal?) { false }
    policy_stub = Object.new
    policy_stub.define_singleton_method(:allowed_to?) { |*_args| allowed }
    component.define_singleton_method(:policy_for) { |**_kwargs| policy_stub }

    component
  end

  class DummyUser; end
end
