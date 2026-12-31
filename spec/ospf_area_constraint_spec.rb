# frozen_string_literal: true

RSpec.describe 'constraints of ospf-area attributes' do
  let(:validator) { Topolint::Validator.new }

  def valid?(network_attr: {}, node_attr: {}, tp_attr: {})
    node = { 'node-id' => 'R1', 'mddo-topology:ospf-area-node-attributes' => node_attr,
             'ietf-network-topology:termination-point' => [
               { 'tp-id' => 'p1', 'mddo-topology:ospf-area-termination-point-attributes' => tp_attr }
             ] }
    network = { 'network-id' => 'ospf_area0', 'network-types' => { 'mddo-topology:ospf-area-network' => {} },
                'mddo-topology:ospf-area-network-attributes' => network_attr, 'node' => [node] }
    validator.validate({ 'ietf-network:networks' => { 'network' => [network] } }).valid?
  end

  def neighbors(*list)
    valid?(tp_attr: { 'neighbor' => list })
  end

  let(:neighbor) { { 'router-id' => '10.0.0.1', 'ip-address' => '192.168.0.1/30' } }

  it 'accepts valid attributes' do
    expect(valid?(network_attr: { 'identifier' => '0.0.0.0' }, tp_attr: { 'area' => 0 })).to be(true)
  end

  it 'checks types of values' do
    expect(valid?(network_attr: { 'identifier' => 0 })).to be(false)
    expect(valid?(tp_attr: { 'network-type' => 'p2p' })).to be(false)
    expect(valid?(tp_attr: { 'area' => -2 })).to be(false)
    expect(valid?(tp_attr: { 'area' => '0.0.0.0' })).to be(false)
    expect(valid?(node_attr: { 'node-type' => 'router' })).to be(false)
  end

  it 'identifies redistributions by protocol' do
    expect(valid?(node_attr: { 'redistribute' => [{ 'protocol' => 'static' }] * 2 })).to be(false)
  end

  it 'identifies neighbors by router-id and ip-address' do
    expect(neighbors(neighbor, neighbor.merge('ip-address' => '192.168.0.5/30'))).to be(true)
    expect(neighbors(neighbor, neighbor)).to be(false)
    expect(neighbors(neighbor.except('ip-address'))).to be(false)
    expect(neighbors(neighbor.merge('ip-address' => 'bad'))).to be(false)
  end
end
