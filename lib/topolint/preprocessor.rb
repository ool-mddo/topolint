# frozen_string_literal: true

module Topolint
  # a network which is specified to validate is not found in the data
  class NetworkNotFound < ArgumentError; end

  # Conversion of raw topology data before validation
  module Preprocessor
    NETWORKS_KEY = 'ietf-network:networks'
    DIFF_STATE_KEY = '_diff_state_'

    module_function

    # @return [Object] copy of the data without diff state
    def strip_diff_state(data)
      case data
      when Hash then data.except(DIFF_STATE_KEY).transform_values { |v| strip_diff_state(v) }
      when Array then data.map { |v| strip_diff_state(v) }
      else data
      end
    end

    # @return [Hash] copy of the data which has only the specified networks
    def select_networks(data, names)
      networks = data.fetch(NETWORKS_KEY)
      list = networks.fetch('network', [])
      # leave a broken structure to be reported by the schema check
      return data unless list.is_a?(Array) && list.all?(Hash)

      selected = list.select { |nw| names.include?(nw['network-id']) }
      missing = names - selected.map { |nw| nw['network-id'] }
      raise NetworkNotFound, "network not found: #{missing.join(', ')}" unless missing.empty?

      data.merge(NETWORKS_KEY => networks.merge('network' => selected))
    end
  end
end
