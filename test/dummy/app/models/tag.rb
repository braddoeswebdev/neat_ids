class Tag < ApplicationRecord
  has_neat_id :tag

  belongs_to :taggable, polymorphic: true
end
