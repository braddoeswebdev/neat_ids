require "test_helper"

class NeatIdsTest < ActiveSupport::TestCase
  test "it has a version number" do
    assert NeatIds::VERSION
  end

  test "default alphabet" do
    assert_equal 36, NeatIds.alphabet.length
  end

  test "default minimum length" do
    assert_equal 24, NeatIds.minimum_length
  end

  test "default salt" do
    assert_equal "", NeatIds.salt
  end

  test "can get Neat ID from original ID" do
    assert_equal users(:one).neat_id, User.neat_id(users(:one).id)
  end

  test "can get neat IDs from multiple original IDs" do
    assert_equal(
      [users(:one).neat_id, users(:two).neat_id, users(:three).neat_id],
      User.neat_ids([users(:one).id, users(:two).id, users(:three).id])
    )
  end

  test "can get original ID from Neat ID" do
    assert_equal users(:one).id, User.decode_neat_id(users(:one).neat_id)
  end

  test "can get original IDs from multiple Neat IDs" do
    assert_equal(
      [users(:one).id, users(:two).id, users(:three).id],
      User.decode_neat_ids([users(:one).neat_id, users(:two).neat_id, users(:three).neat_id])
    )
  end

  test "decoding rejects a neat ID with the wrong prefix" do
    assert_rejects_neat_id "tab_#{user_hash}"
  end

  test "decoding rejects a hash without a prefix" do
    assert_rejects_neat_id user_hash
  end

  test "decoding rejects characters outside the alphabet" do
    invalid = "user_#{user_hash.insert(10, "-")}"
    assert_rejects_neat_id invalid
    assert_nil NeatIds.find(invalid)
  end

  test "decoding with fallback returns the original value for invalid neat IDs" do
    assert_equal "tab_#{user_hash}", User._neat_id.decode("tab_#{user_hash}", fallback: true)
    assert_equal "user_abc-def", User._neat_id.decode("user_abc-def", fallback: true)
  end

  test "has a Neat ID" do
    neat_id = users(:one).neat_id
    assert_not_nil neat_id
    assert neat_id.start_with?("user_")
  end

  test "can lookup by Neat ID" do
    user = users(:one)
    assert_equal user, User.find_by_neat_id(user.neat_id)
  end

  test "to param" do
    assert users(:one).to_param.start_with?("user_")
  end

  test "overridden finders" do
    user = users(:one)
    assert_equal user, User.find(user.neat_id)
  end

  test "overridden finders with multiple args" do
    user = users(:one)
    user2 = users(:two)
    assert_equal [user, user2], User.find(user.neat_id, user2.neat_id)
  end

  test "overridden finders with array args" do
    user = users(:one)
    user2 = users(:two)
    assert_equal [user, user2], User.find([user.neat_id, user2.neat_id])
  end

  test "overridden finders with single array args" do
    user = users(:one)
    assert_equal [user], User.find([user.neat_id])
  end

  test "minimum length" do
    assert_equal 24 + 5, accounts(:one).neat_id.length
  end

  test "doesn't override find when disabled" do
    assert_raises ActiveRecord::RecordNotFound do
      Account.find accounts(:one).neat_id
    end
  end

  test "doesn't override to_param when disabled" do
    account = accounts(:one)
    assert_not_equal account.neat_id, account.to_param
  end

  test "find looks up the correct model" do
    user = users(:one)
    assert_equal user, NeatIds.find(user.neat_id)
  end

  test "find with invalid prefix" do
    assert_raises NeatIds::Error do
      NeatIds.find("unknown_1")
    end
  end

  test "split_id" do
    assert_equal ["user", "1234"], NeatIds.split_id("user_1234")
  end

  test "can use a custom alphabet" do
    default_encoder = NeatIds::NeatId.new(User, "user", alphabet: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890")
    custom_encoder = NeatIds::NeatId.new(User, "user", alphabet: "5N6y2rljDQak4xgzn8ZR1oKYLmJpEbVq3OBv9WwXPMe7")

    default = default_encoder.encode(1)
    custom = custom_encoder.encode(1)

    assert_not_equal default, custom
    assert_equal default_encoder.decode(default), custom_encoder.decode(custom)
  end

  test "can change the default delimiter" do
    slash = NeatIds::NeatId.new(User, "user", delimiter: "/")

    assert slash.encode(1).start_with?("user/")
  end

  test "can use a custom salt" do
    default_encoder = NeatIds::NeatId.new(User, "user")
    custom_encoder = NeatIds::NeatId.new(User, "user", salt: "truffle")

    default = default_encoder.encode(1)
    custom = custom_encoder.encode(1)

    assert_not_equal default, custom
    assert_equal default_encoder.decode(default), custom_encoder.decode(custom)
  end

  test "checks for a valid id upon decoding" do
    prefix = NeatIds::NeatId.new(User, "user")
    sqids = Sqids.new(minimum_length: NeatIds.minimum_length, alphabet: NeatIds.alphabet)

    first = prefix.encode([1])
    second = sqids.encode([1])

    assert_not_equal first.delete_prefix("user" + NeatIds.delimiter), second
    assert_equal prefix.decode(second, fallback: true), second

    decoded = sqids.decode(second)
    assert_equal decoded.size, 1
    assert_equal decoded.first, 1
  end

  # See https://github.com/jcypret/hashid-rails/pull/46/files
  test "works with fixtures" do
    assert_nothing_raised do
      users(:one)
    end
  end

  test "works with relations" do
    user = users(:one)
    assert_equal user, User.default_scoped.find(user.to_param)
  end

  test "works with has_many" do
    user = users(:one)
    post = user.posts.first
    assert_equal post, user.posts.find(post.to_param)
  end

  test "can override salt on model" do
    assert_equal "accountsabcd", Account._neat_id.salt
  end

  test "decode with fallback false returns nil for regular ID" do
    assert_nil Team._neat_id.decode(1)
  end

  test "disabled fallback allows find by neat id" do
    team = Team.find_by(id: ActiveRecord::FixtureSet.identify(:one))
    assert_equal team, Team.find(team.neat_id)
  end

  test "disabled fallback allows finding several records and finding inside a scope" do
    team, team2 = Team.order(:id).to_a
    assert_equal [team, team2], Team.find(team.neat_id, team2.neat_id).sort_by(&:id)
    assert_equal [team], Team.find([team.neat_id])
    assert_equal team, Team.unscoped { Team.find(team.neat_id) }
    assert_raises(NeatIds::Error) { Team.find(team.neat_id, team2.id) }
  end

  test "disabled fallback raises an error if not neat_id" do
    assert_raises NeatIds::Error do
      Team.find(ActiveRecord::FixtureSet.identify(:one))
    end
  end

  test "find by prefixed ID on association" do
    account = accounts(:one)
    assert_equal account, account.user.accounts.find(account.neat_id)
  end

  test "calling find on an associated model without neat id succeeds" do
    nonprefixed_item = nonprefixed_items(:one)
    user = users(:one)

    assert_equal user.nonprefixed_items.find(nonprefixed_item.id), nonprefixed_item
    assert_raises(ActiveRecord::RecordNotFound) { user.nonprefixed_items.find(9999999) }
  end

  test "calling to_param on non-persisted record" do
    assert_nil Post.new.to_param
  end

  test "helper for getting neat ID from belongs to models when associated model has neat ID" do
    post = posts(:one)
    assert_equal post.user_neat_id, post.user.neat_id
  end

  test "no helper for getting neat ID from belongs to models when associated model does not have neat ID" do
    post = posts(:one)
    assert_raises NoMethodError do
      post.nonprefixed_item_neat_id
    end
  end

  test "setter for using neat ID while creating models with mass assignment" do
    post = Post.create!(user_neat_id: users(:two).neat_id)
    assert_equal users(:two), post.user
  end

  test "no setter for using neat ID while creating models with mass assignment when associated model does not have neat ID" do
    assert_raises ActiveModel::UnknownAttributeError do
      Post.create!(user: users(:two), nonprefixed_item_neat_id: "abc123")
    end
  end

  test "setter for belongs to models that have neat IDs" do
    post = Post.new
    post.user_neat_id = users(:two).neat_id
    assert_equal users(:two), post.user
  end

  test "setter not created on models without has_neat_id" do
    assert_raises NoMethodError do
      NonprefixedItem.new.user_neat_id
    end
  end

  test "setter not created on polymorphic belongs to models" do
    assert_raises NoMethodError do
      Tag.new.taggable_neat_id
    end
  end

  test "can retrieve a decoded ID from a neat ID" do
    user = users(:one)
    assert_equal NeatIds.decode_neat_id(user.neat_id), user.id
  end

  test "decoded id returns actual id if passed a non-neat_id" do
    user = users(:one)
    assert_equal NeatIds.decode_neat_id(user.id), user.id
  end

  if NeatIds::Test.rails71_and_up?
    test "compound primary - can get neat ID from original ID" do
      assert compound_primary_items(:one).id.is_a?(Array)
      assert_equal compound_primary_items(:one).neat_id, CompoundPrimaryItem.neat_id(compound_primary_items(:one).id)
    end

    test "compound primary - checks for a valid id upon decoding" do
      prefix = NeatIds::NeatId.new(CompoundPrimaryItem, "compound")
      sqids = Sqids.new(minimum_length: NeatIds.minimum_length, alphabet: NeatIds.alphabet)

      first = prefix.encode([1, 1])
      second = sqids.encode([1, 1])

      assert_not_equal first.delete_prefix("compound" + NeatIds.delimiter), second
      assert_equal prefix.decode(second, fallback: true), second

      decoded = sqids.decode(second)
      assert_equal decoded.size, 2
      assert_equal decoded, [1, 1]

      prefix_decoded = prefix.decode(first)
      assert_equal prefix_decoded, [1, 1]
    end

    test "compound primary - rejects a hash with the wrong number of ids" do
      prefix = NeatIds::NeatId.new(CompoundPrimaryItem, "compound")
      assert_nil prefix.decode(prefix.encode(1))
      assert_nil prefix.decode(prefix.encode([1, 1, 1]))
    end
  end

  test "rejects a hash of several ids on a single column primary key" do
    several = User._neat_id.encode([users(:one).id, users(:two).id])

    assert_nil User.decode_neat_id(several)
    assert_nil User.find_by_neat_id(several)
    assert_raises(ActiveRecord::RecordNotFound) { User.find(several) }
    refute User.exists?(several)
  end

  test "register_prefix adds the expected prefix and model" do
    model = Class.new(ApplicationRecord) do
      def self.name
        "TestModel"
      end
    end

    NeatIds.register_prefix("test_model", model: model)
    assert_equal model, NeatIds.models["test_model"]
  end

  test "has_neat_id raises when prefix was already used" do
    assert NeatIds.models.key?("user")
    assert_raises NeatIds::Error do
      Class.new(ApplicationRecord) do
        def self.name
          "TestModel"
        end

        has_neat_id :user
      end
    end
  end

  test "register_prefix allows a reloaded model with the same name" do
    reloaded = Class.new(ApplicationRecord) do
      def self.name
        "User"
      end
    end

    NeatIds.register_prefix("user", model: reloaded)
    assert_equal reloaded, NeatIds.models["user"]
  ensure
    NeatIds.models["user"] = User
  end

  test "register_prefix error names the model already using the prefix" do
    error = assert_raises NeatIds::Error do
      NeatIds.register_prefix("user", model: Account)
    end
    assert_equal "Prefix user already defined for model User", error.message
  end

  test "neat_ids on relation returns array of neat IDs" do
    neat_ids = User.all.neat_ids
    assert_equal 3, neat_ids.length
    assert neat_ids.all? { |id| id.start_with?("user_") }
  end

  test "neat_ids on scoped relation" do
    user = users(:one)
    neat_ids = User.where(id: user.id).neat_ids
    assert_equal [user.neat_id], neat_ids
  end

  test "neat_ids on has_many relation" do
    user = users(:one)
    post_neat_ids = user.posts.neat_ids
    assert post_neat_ids.all? { |id| id.start_with?("post_") }
  end

  test "neat_ids on empty relation returns empty array" do
    assert_equal [], User.where(id: -1).neat_ids
  end

  test "neat_ids on relation with override_find: false" do
    neat_ids = Account.all.neat_ids
    assert neat_ids.all? { |id| id.start_with?("acct_") }
  end

  test "neat_ids on scoped relation with override_find: false" do
    account = accounts(:one)
    neat_ids = Account.where(id: account.id).neat_ids
    assert_equal [account.neat_id], neat_ids
  end

  test "neat_ids on has_many association with override_find: false" do
    user = users(:one)
    account_neat_ids = user.accounts.neat_ids
    assert account_neat_ids.all? { |id| id.start_with?("acct_") }
  end

  test "neat_ids on empty relation with override_find: false" do
    assert_equal [], Account.where(id: -1).neat_ids
  end

  test "encode and decode UUIDs as neat_ids" do
    uuid = "123e4567-e89b-12d3-a456-426614174000"
    encoder = NeatIds::NeatId.new(User, "user")
    neat_id = encoder.encode(uuid)
    assert neat_id.start_with?("user_")
    decoded = encoder.decode(neat_id)
    assert_equal uuid, decoded
  end

  test "sqids max_value is a fixed platform-independent constant" do
    # The upstream sqids gem derives max_value from the machine word size
    # (`0.size`), which on 32-bit ARM (e.g. Raspberry Pi 2) collapses to
    # 2**30 - 1 = 1073741823. On that hardware, encoding a UUID whose 32-bit
    # chunks exceed that limit raises "Encoding supports numbers between 0 and
    # 1073741823". NeatIds pins max_value so IDs encode identically everywhere.
    assert_equal 9007199254740991, Sqids.max_value # 2**53 - 1
  end

  test "encodes UUIDs whose integer chunks exceed the 32-bit limit" do
    # Each 32-bit chunk of ffffffff-... is 4294967295, far above 1073741823.
    uuid = "ffffffff-ffff-ffff-ffff-ffffffffffff"
    encoder = NeatIds::NeatId.new(User, "user")
    neat_id = encoder.encode(uuid)
    assert neat_id.start_with?("user_")
    assert_equal uuid, encoder.decode(neat_id)
  end

  test "encode and decode integer as neat_id" do
    num = 42
    encoder = NeatIds::NeatId.new(User, "user")
    neat_id = encoder.encode(num)
    assert neat_id.start_with?("user_")
    decoded = encoder.decode(neat_id)
    assert_equal num, decoded
  end

  test "exists? with neat ID" do
    user = users(:one)
    assert User.exists?(user.neat_id)
    refute User.exists?(User.neat_id(999_999))
  end

  test "exists? with neat ID on relations and associations" do
    user = users(:one)
    account = accounts(:one)
    assert User.where(id: user.id).exists?(user.neat_id)
    refute User.where.not(id: user.id).exists?(user.neat_id)
    assert user.accounts.exists?(account.neat_id)
    refute users(:two).accounts.exists?(account.neat_id)
  end

  test "exists? with regular IDs and conditions" do
    user = users(:one)
    assert User.exists?
    assert User.exists?(user.id)
    assert User.exists?(user.id.to_s)
    assert User.exists?(id: user.id)
    refute User.exists?(false)
  end

  test "exists? with fallback false rejects unprefixed strings" do
    team = Team.find_by(id: ActiveRecord::FixtureSet.identify(:one))
    assert Team.exists?(team.neat_id)
    refute Team.exists?(team.id.to_s)
    refute Team.exists?("garbage")
  end

  test "exists? with fallback false still accepts Integer IDs used by Rails internals" do
    team = Team.find_by(id: ActiveRecord::FixtureSet.identify(:one))
    assert Team.exists?(team.id)
    assert Team.where(id: team.id).include?(team)
  end

  test "include? on unloaded association uses exists? with Integer IDs" do
    user = users(:one)
    assert user.posts.include?(user.posts.first)
  end

  test "exists? still decodes neat IDs with override_find: false" do
    assert Account.exists?(accounts(:one).neat_id)
  end

  test "exists? is not overridden with override_exists: false" do
    post = posts(:one)
    refute Post.exists?(post.neat_id)
    refute users(:one).posts.exists?(post.neat_id)
    assert Post.exists?(post.id)
  end

  test "neat_ids on relations and associations accepts IDs" do
    user = users(:one)
    ids = [users(:one).id, users(:two).id]
    assert_equal User.neat_ids(ids), User.where(id: user.id).neat_ids(ids)
    assert_equal Post.neat_ids(ids), user.posts.neat_ids(ids)
  end

  test "belongs_to to a class that can't be loaded doesn't raise when defined" do
    model = Class.new(ApplicationRecord) do
      self.table_name = "posts"

      def self.name
        "MissingAssociationPost"
      end

      has_neat_id :missing_association_post
      belongs_to :missing_thing, optional: true
    end

    refute model.new.respond_to?(:missing_thing_neat_id)
  end

  test "works with GlobalID" do
    user = users(:one)
    assert_equal user, GlobalID::Locator.locate(user.to_global_id)
    assert_equal user, GlobalID::Locator.locate_signed(user.to_signed_global_id)
  end

  test "works with GlobalID when fallback is disabled" do
    team = Team.find_by(id: ActiveRecord::FixtureSet.identify(:one))
    team2 = Team.find_by(id: ActiveRecord::FixtureSet.identify(:two))
    assert_equal team, GlobalID::Locator.locate(team.to_global_id)
    assert_equal team, GlobalID::Locator.locate_signed(team.to_signed_global_id)
    assert_equal [team, team2], GlobalID::Locator.locate_many([team.to_global_id, team2.to_global_id])
    assert_equal [team], GlobalID::Locator.locate_many([team.to_global_id], ignore_missing: true)
  end

  private

  def user_hash
    users(:one).neat_id.delete_prefix("user_")
  end

  def assert_rejects_neat_id(id)
    assert_nil User.decode_neat_id(id)
    assert_nil User.find_by_neat_id(id)
    refute User.exists?(id)
    assert_raises(ActiveRecord::RecordNotFound) { User.find(id) }
    assert_raises(ActiveRecord::RecordNotFound) { User.find_by_neat_id!(id) }
  end
end
