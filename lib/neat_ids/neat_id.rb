module NeatIds
  class NeatId
    attr_reader :sqids, :prefix, :salt

    TOKEN = 123

    def initialize(model, prefix, min_length: NeatIds.minimum_length, alphabet: NeatIds.alphabet, delimiter: NeatIds.delimiter, salt: NeatIds.salt, **options)
      @model = model
      @prefix = prefix.to_s
      @delimiter = delimiter.to_s
      @salt = "#{model.table_name}#{salt}"
      @sqids = Sqids.new(min_length: min_length, alphabet: shuffle_alphabet(alphabet))
    end

    def encode(id)
      return if id.nil?
      if uuid?(id)
        nums = uuid_to_ints(id)
        return @prefix + @delimiter + @sqids.encode([TOKEN] + nums)
      end
      @prefix + @delimiter + @sqids.encode([TOKEN] + Array.wrap(id))
    end

    def decode(id, fallback: false)
      fallback_value = fallback ? id : nil
      prefix, id_without_prefix = NeatIds.split_id(id, @delimiter)

      # Reject IDs whose prefix isn't ours, even if the hash would decode
      return fallback_value unless prefix == @prefix

      decoded_hashid = @sqids.decode(id_without_prefix)

      if !valid?(decoded_hashid)
        fallback_value
      else
        _, *ids = decoded_hashid
        if ids.size == 4 && ids.all? { |n| n.is_a?(Integer) && n >= 0 && n <= 0xFFFFFFFF }
          ints_to_uuid(ids)
        else
          (ids.size == 1) ? ids.first : ids
        end
      end
    end

    private

    def shuffle_alphabet(alphabet)
      chars = alphabet.chars
      i = 0
      p = 0
      len = chars.length

      salt_length = @salt.length
      while i < len
        v = salt_length.zero? ? 0 : @salt.getbyte(i % salt_length)
        p += v
        j = (v + p + i) % len
        chars[i], chars[j] = chars[j], chars[i]
        i += 1
      end

      chars.join
    end

    # The number of IDs must match the primary key, so a hash of several IDs
    # can't be used on a single column primary key (and vice versa). UUIDs are
    # the exception: they encode as TOKEN plus four 32-bit integer chunks.
    def valid?(decoded_hashid)
      return false unless decoded_hashid.first == TOKEN

      ids = decoded_hashid.drop(1)
      ids.size == primary_key_size || uuid_ids?(ids)
    end

    def uuid_ids?(ids)
      ids.size == 4 && ids.all? { |n| n.is_a?(Integer) && n >= 0 && n <= 0xFFFFFFFF }
    end

    # Read lazily since the primary key isn't known when `has_neat_id` is called
    def primary_key_size
      Array.wrap(@model.primary_key).size
    end

    def uuid?(id)
      id.is_a?(String) && id.match?(/\A[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\z/)
    end

    def uuid_to_ints(uuid)
      hex = uuid.delete("-")
      [0, 8, 16, 24].map { |i| hex[i, 8].to_i(16) }
    end

    def ints_to_uuid(ints)
      hex = ints.map { |n| n.to_s(16).rjust(8, "0") }.join
      "#{hex[0, 8]}-#{hex[8, 4]}-#{hex[12, 4]}-#{hex[16, 4]}-#{hex[20, 12]}"
    end
  end
end
