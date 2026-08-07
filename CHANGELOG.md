# 1.1.0

* Fix encoding on 32-bit architectures (e.g. Raspberry Pi 2). The upstream
  `sqids` gem derives its maximum encodable number from the machine word size,
  which on 32-bit platforms caps out at 1073741823 — too low for UUID integer
  chunks. NeatIds now pins `Sqids.max_value` to a fixed, platform-independent
  constant, so IDs encode identically on all architectures.

* Pull in upstream changes, including:

    * [Breaking] Remove `exists?` override.

To continue using `exists?`, you can decode the ID first:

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
