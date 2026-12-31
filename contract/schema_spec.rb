# frozen_string_literal: true

require_relative 'support/yang_tree'

# names of the top level containers which have a contract spec
COVERED_BY_CONTRACT = [
  'networks-attributes',
  *%w[l1 l2 l3 ospf-area bgp-proc bgp-as].flat_map do |layer|
    ["#{layer}-network", *%w[network node termination-point link].map { |t| "#{layer}-#{t}-attributes" }]
  end
].freeze

RSpec.describe 'contract coverage of mddo-topology' do
  it 'has contract specs for all definitions' do
    top_names = YangTree.mddo_paths.map { |path| path.split('/').first }.uniq
    expect(top_names).to match_array(COVERED_BY_CONTRACT)
  end
end
