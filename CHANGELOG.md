# 1.1.1

* Pull in upstream changes, including:

* Fix decoding to reject prefix IDs with the wrong prefix, no prefix, or characters outside the alphabet. Previously, `find`, `find_by_prefix_id`, and `exists?` accepted any prefix as long as the hash decoded, and invalid characters raised `Hashids::InputError`. All three cases now behave like any other invalid ID, returning `nil` or raising `ActiveRecord::RecordNotFound`.
* Reject prefix IDs that encode a different number of IDs than the model's primary key. Previously, a hash of several IDs on a single column primary key decoded to an array, so `find_by_prefix_id` matched one of several records and `find` returned an array. #114
* Fix `belongs_to` raising `TypeError` on Rails main.
* Fix background jobs raising `ActiveJob::DeserializationError` when given a record from a model with `fallback: false`. GlobalID finds records by their regular IDs, which `find` rejects for these models.

* Fix `find` rejecting valid prefix IDs with `fallback: false` when finding several records, through a `has_many`, or inside `unscoped`.

# 1.1.0

* Fix encoding on 32-bit architectures (e.g. Raspberry Pi 2). The upstream
  `sqids` gem derives its maximum encodable number from the machine word size,
  which on 32-bit platforms caps out at 1073741823 — too low for UUID integer
  chunks. NeatIds now pins `Sqids.max_value` to a fixed, platform-independent
  constant, so IDs encode identically on all architectures.

* Pull in upstream changes, including:

    * [Breaking] Remove `exists?` override.

    * [Breaking] Raise `PrefixedIds::Error` when two models use the same prefix. Previously, `PrefixedIds.find` silently used whichever model was defined last.

    * Fix `exists?` with prefix IDs. It now works on relations and associations, can be called without arguments, and respects `fallback`. With `fallback: true` (the default), regular IDs as strings like `exists?("123")` now return `true`, matching `find`. With `fallback: false`, strings that aren't valid prefix IDs return `false`.

```ruby
User.exists? User.decode_neat_id(params[:id])
```

    * Add salt support (derived from the model table name plus an optional salt)
    * Add `neat_id` helpers to `belongs_to` associations

```ruby
Post.create(user_neat_id: "user_1234")
post.user_neat_id
```

    * Add `neat_ids` to relations

```ruby
Post.all.neat_ids #=> ["post_1234", "post_5678"]
 ```

# 1.0.1

* Fix an issue with reloading constants in development

# 1.0.0

* Initial release
