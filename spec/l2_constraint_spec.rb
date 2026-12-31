# frozen_string_literal: true

RSpec.describe 'constraints of layer2 attributes' do
  let(:validator) { Topolint::Validator.new }

  def valid?(node_attr: {}, tp_attr: {}, extra: {})
    node = { 'node-id' => 'R1', 'mddo-topology:l2-node-attributes' => node_attr, **extra,
             'ietf-network-topology:termination-point' => [
               { 'tp-id' => 'p1', 'mddo-topology:l2-termination-point-attributes' => tp_attr }
             ] }
    network = { 'network-id' => 'layer2', 'network-types' => { 'mddo-topology:l2-network' => {} }, 'node' => [node] }
    validator.validate({ 'ietf-network:networks' => { 'network' => [network] } }).valid?
  end

  it 'accepts valid attributes' do
    expect(valid?(node_attr: { 'vlan-id' => 0 }, tp_attr: { 'switchport-mode' => 'trunk' })).to be(true)
  end

  it 'checks the range of vlan-id' do
    expect(valid?(node_attr: { 'vlan-id' => 4095 })).to be(false)
    expect(valid?(node_attr: { 'vlan-id' => '10' })).to be(false)
  end

  it 'checks switchport-mode and encapsulation' do
    expect(valid?(tp_attr: { 'switchport-mode' => 'TRUNK' })).to be(false)
    expect(valid?(tp_attr: { 'encapsulation' => 'qinq' })).to be(false)
  end

  it 'rejects attributes of another layer' do
    expect(valid?(extra: { 'mddo-topology:l1-node-attributes' => { 'os-type' => 'juniper' } })).to be(false)
  end
end
