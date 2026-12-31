require "neat_ids/version"
require "neat_ids/engine"

require "sqids"

# The upstream sqids gem derives its max encodable number from `0.size`
# (the machine word size). On 32-bit platforms (e.g. arm32) that yields
# 2**30 - 1 = 1073741823, which is too small for the 32-bit integer chunks
# used to encode UUIDs and breaks encoding on machines like the Raspberry Pi 2.
# `max_value` only acts as an upper-bound guard in `Sqids#encode`; it does not
# affect the encoding/decoding algorithm, so pinning it to a fixed constant is
# safe and produces identical IDs on every platform.
class Sqids
  def self.max_value
    9007199254740991 # 2**53 - 1, per the Sqids spec
  end
end

module NeatIds
  class Error < StandardError; end

  autoload :NeatId, "neat_ids/neat_id"

  mattr_accessor :delimiter, default: "_"
  mattr_accessor :alphabet, default: "abcdefghijklmnopqrstuvwxyz1234567890"
  mattr_accessor :minimum_length, default: 24
  mattr_accessor :salt, default: ""

  mattr_accessor :models, default: {}

  def self.find(neat_id)
    prefix, _ = split_id(neat_id)
    models.fetch(prefix).find_by_neat_id(neat_id)
  rescue KeyError
    raise Error, "Unable to find model with prefix `#{prefix}`. Available prefixes are: #{models.keys.join(", ")}"
  end

  # Returns a decoded ID from a neat_id
  def self.decode_neat_id(neat_id)
    return neat_id if neat_id.nil? || neat_id.is_a?(Integer)
    return neat_id unless models.keys.any? { |key| neat_id.to_s.start_with?("#{key}#{delimiter}") }

    model_name, _ = split_id(neat_id)

    models.fetch(model_name).decode_neat_id(neat_id)
  end

  # Splits a prefixed ID into its prefix and ID
  def self.split_id(neat_id, delimiter = NeatIds.delimiter)
    prefix, _, id = neat_id.to_s.rpartition(delimiter)
    [prefix, id]
  end

  def self.register_prefix(prefix, model:)
    if (existing_model = NeatIds.models[prefix]) && existing_model.name != model.name
      raise Error, "Prefix #{prefix} already defined for model #{existing_model}"
    end

    NeatIds.models[prefix] = model
  end

  # Rails can call `find` again on a relation with IDs we already decoded, and GlobalID calls it with regular IDs.
  # Only the same IDs for the same model are let through, so other lookups in callbacks still reject regular IDs
  def self.with_decoded_ids(model, ids)
    previous = Thread.current[:neat_ids_decoded]
    Thread.current[:neat_ids_decoded] = [model, ids]
    yield
  ensure
    Thread.current[:neat_ids_decoded] = previous
  end

  def self.decoded_ids?(model, ids)
    Thread.current[:neat_ids_decoded] == [model, ids]
  end

  # Adds `has_neat_id` method
  module Rails
    extend ActiveSupport::Concern

    included do
      class_attribute :_neat_id
      class_attribute :_neat_id_fallback
      class_attribute :_neat_id_override_exists
    end

    class_methods do
      def has_neat_id(prefix, override_find: true, override_param: true, override_exists: true, fallback: true, **options)
        include Attribute
        include Finder if override_find
        include ToParam if override_param
        self._neat_id = NeatId.new(self, prefix, **options)
        self._neat_id_fallback = fallback
        self._neat_id_override_exists = override_exists

        # Register with NeatIds to support NeatIds#find
        NeatIds.register_prefix(prefix.to_s, model: self)
      end
    end
  end

  # Decodes neat IDs passed to `exists?` unless disabled with `override_exists: false`
  module Exists
    # Only Strings are decoded. Rails calls exists? internally with Integer IDs and conditions, so those pass through
    def exists?(conditions = :none)
      return super unless _neat_id_override_exists && _neat_id.present? && conditions.is_a?(String)

      id = _neat_id.decode(conditions, fallback: _neat_id_fallback)
      id.nil? ? false : super(id)
    end
  end

  # Included when a module uses `has_neat_id`
  module Attribute
    extend ActiveSupport::Concern

    included do
      extend Exists
    end

    # Methods added to relations and has_many associations
    module RelationMethods
      include Exists

      # Without arguments, returns prefix IDs for the records in the relation
      def neat_ids(ids = nil)
        klass.neat_ids(ids || pluck(:id))
      end
    end

    class_methods do
      def find_by_neat_id(id)
        find_by(id: _neat_id.decode(id))
      end

      def find_by_neat_id!(id)
        find_by!(id: _neat_id.decode(id))
      end

      def neat_id(id)
        _neat_id.encode(id)
      end

      def neat_ids(ids)
        ids.map { |id| neat_id(id) }
      end

      def decode_neat_id(id)
        _neat_id.decode(id)
      end

      def decode_neat_ids(ids)
        ids.map { |id| decode_neat_id(id) }
      end

      def relation
        super.tap { |r| r.extend RelationMethods }
      end

      def has_many(*args, &block)
        options = args.extract_options!
        options[:extend] = Array(options[:extend]).push(RelationMethods)
        super(*args, **options, &block)
      end
    end

    def neat_id
      _neat_id.encode(id)
    end
  end

  module Finder
    extend ActiveSupport::Concern

    class_methods do
      def find(*ids)
        model = is_a?(Class) ? self : klass

        # Skip if model doesn't use neat ids
        return super if _neat_id.blank? || NeatIds.decoded_ids?(model, ids)

        neat_ids = ids.flatten.map do |id|
          neat_id = _neat_id.decode(id, fallback: _neat_id_fallback)
          raise Error, "#{id} is not a valid neat_id" if !_neat_id_fallback && neat_id.nil?
          neat_id
        end
        neat_ids = [neat_ids] if ids.first.is_a?(Array)

        NeatIds.with_decoded_ids(model, neat_ids) { super(*neat_ids) }
      end

      def relation
        super.tap { |r| r.extend ClassMethods, Attribute::RelationMethods }
      end

      def belongs_to(name, *args, **options, &block)
        super

        reflection = reflect_on_association(name)
        return if reflection.polymorphic?

        # Skip helpers if the associated class can't be loaded yet, so Rails only raises when the association is used
        klass = begin
          reflection.klass
        rescue NameError
          nil
        end
        return if klass.nil? || klass._neat_id.blank?

        generated_association_methods.class_eval <<-CODE, __FILE__, __LINE__ + 1
          def #{name}_neat_id
            #{klass}._neat_id.encode(#{reflection.foreign_key})
          end

          def #{name}_neat_id=(neat_id)
            decoded_id = #{klass}._neat_id.decode(neat_id, fallback: #{klass}._neat_id_fallback)
            send("#{reflection.foreign_key}=", decoded_id)
          end
        CODE
      end

      def has_many(*args, &block)
        options = args.extract_options!
        options[:extend] = Array(options[:extend]).push(ClassMethods, Attribute::RelationMethods)
        super(*args, **options, &block)
      end
    end
  end

  # GlobalID finds records by regular IDs, which `find` rejects with `fallback: false`
  module GlobalIDLocator
    def locate(gid, *)
      return super unless rejects_regular_ids?(gid.model_class)

      NeatIds.with_decoded_ids(gid.model_class, [gid.model_id]) { super }
    end

    private

    def find_records(model_class, ids, options)
      return super unless rejects_regular_ids?(model_class)

      NeatIds.with_decoded_ids(model_class, [ids]) { super }
    end

    def rejects_regular_ids?(model_class)
      model_class < Finder && !model_class._neat_id_fallback
    end
  end

  module ToParam
    extend ActiveSupport::Concern

    def to_param
      _neat_id.encode(id)
    end
  end
end
