# frozen_string_literal: true

require 'netomox'
require_relative 'yang_tree'

# helpers to compare mddo-topology and netomox
module ContractHelpers
  # attribute class of netomox for the key (e.g. "l3-node-attributes")
  def klass_of(owner, name)
    owner::ATTR_KEY_KLASS_LIST.find { |a| a[:key] == "mddo-topology:#{name}" }.fetch(:klass)
  end

  # keys of the JSON data which the netomox attribute class reads and writes
  def netomox_keys(klass)
    attribute = klass.new({}, 'contract-test')
    table = attribute.instance_variable_get(:@attr_table)
    attribute.keys.map { |key| table.ext_of(key) }
  end

  # paths of the keys in the data which belong to mddo attributes
  def data_paths(data, path = nil)
    case data
    when Array then data.flat_map { |v| data_paths(v, path) }
    when Hash
      data.flat_map do |key, value|
        name = key.delete_prefix('mddo-topology:')
        child = if path then "#{path}/#{key}"
                elsif name != key then name
                end
        [child, *data_paths(value, child)].compact
      end
    else []
    end
  end

  def through_netomox(data)
    output = JSON.parse(JSON.generate(Netomox::Topology::Networks.new(data).to_data))
    Topolint::Preprocessor.strip_diff_state(output)
  end
end
