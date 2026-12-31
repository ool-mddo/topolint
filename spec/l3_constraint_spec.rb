# frozen_string_literal: true

RSpec.describe 'constraints of layer3 attributes' do
  let(:validator) { Topolint::Validator.new }

  def valid?(node_attr: {}, tp_attr: {})
    node = { 'node-id' => 'R1', 'mddo-topology:l3-node-attributes' => node_attr,
             'ietf-network-topology:termination-point' => [
               { 'tp-id' => 'p1', 'mddo-topology:l3-termination-point-attributes' => tp_attr }
             ] }
    network = { 'network-id' => 'layer3', 'network-types' => { 'mddo-topology:l3-network' => {} }, 'node' => [node] }
    validator.validate({ 'ietf-network:networks' => { 'network' => [network] } }).valid?
  end

  def fhrp(*groups)
    valid?(tp_attr: { 'fhrp' => groups.map { |g| { 'protocol' => 'vrrp', 'group-id' => 1 }.merge(g) } })
  end

  def policies(*list)
    valid?(node_attr: { 'firewall' => { 'policies' => list } })
  end

  def policy(to_zone: 'WAN', rules: [{ 'name' => 'r1', 'action' => 'permit' }])
    { 'from_zone' => 'LAN', 'to_zone' => to_zone, 'rules' => rules }
  end

  def interface(attr)
    pair = { 'primary' => { 'name' => 'R1', 'atypical_interfaces' => [{ 'name' => 'fab0' }.merge(attr)] } }
    valid?(node_attr: { 'firewall' => { 'pair' => pair } })
  end

  it 'identifies prefixes of a node by the prefix' do
    prefix = { 'prefix' => '10.0.0.0/24' }
    expect(valid?(node_attr: { 'prefix' => [prefix, { 'prefix' => '10.0.1.0/24' }] })).to be(true)
    expect(valid?(node_attr: { 'prefix' => [prefix, prefix] })).to be(false)
    expect(valid?(node_attr: { 'prefix' => [{ 'metric' => 1 }] })).to be(false)
  end

  it 'requires an IP address or discard as the next hop of static routes' do
    route = { 'prefix' => '10.0.0.0/8', 'interface' => 'eth0' }
    ['10.0.0.1', 'discard'].each do |next_hop|
      expect(valid?(node_attr: { 'static-route' => [route.merge('next-hop' => next_hop)] })).to be(true)
    end
    ['', 'AUTO/NONE(-1l)'].each do |next_hop|
      expect(valid?(node_attr: { 'static-route' => [route.merge('next-hop' => next_hop)] })).to be(false), next_hop
    end
  end

  it 'identifies FHRP groups by protocol and group-id' do
    expect(fhrp({}, { 'protocol' => 'hsrp' })).to be(true)
    expect(fhrp({}, { 'group-id' => 2 })).to be(true)
    expect(fhrp({}, {})).to be(false)
  end

  it 'checks values of FHRP groups' do
    expect(fhrp({ 'protocol' => 'VRRP' })).to be(false)
    expect(fhrp({ 'virtual-address' => ['10.0.0.1/24'] })).to be(false)
    expect(fhrp({ 'priority' => 256 })).to be(false)
    expect(fhrp({ 'group-id' => 4096 })).to be(false)
  end

  it 'identifies firewall policies by zones, and rules by name' do
    expect(policies(policy, policy(to_zone: 'DMZ'))).to be(true)
    expect(policies(policy, policy)).to be(false)
    rule = { 'name' => 'r1', 'action' => 'deny' }
    expect(policies(policy(rules: [rule, rule]))).to be(false)
  end

  it 'requires a known action for firewall rules' do
    [{}, { 'action' => '' }, { 'action' => 'accept' }].each do |action|
      expect(policies(policy(rules: [{ 'name' => 'r1' }.merge(action)]))).to be(false), action.to_s
    end
  end

  it 'allows fabric options only for fabric interfaces' do
    options = { 'fabric_options' => { 'member_interfaces' => ['ge-0/0/0'] } }
    expect(interface(options.merge('role' => 'fabric'))).to be(true)
    expect(interface(options.merge('role' => 'control'))).to be(false)
    expect(interface('role' => 'data')).to be(false)
  end
end
