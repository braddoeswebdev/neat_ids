module NeatIds
  class Engine < ::Rails::Engine
    initializer "neat_ids.model" do
      ActiveSupport.on_load(:active_record) do
        include NeatIds::Rails
      end
    end

    initializer "neat_ids.global_id" do
      if defined?(GlobalID::Locator::BaseLocator)
        GlobalID::Locator::BaseLocator.prepend NeatIds::GlobalIDLocator
      end
    end
  end
end
