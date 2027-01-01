# frozen_string_literal: true

RSpec.describe 'constraints of bgp-proc attributes' do
  let(:validator) { Topolint::Validator.new }

  def valid?(node_attr: {}, tp_attr: {})
    node = { 'node-id' => 'R1', 'mddo-topology:bgp-proc-node-attributes' => node_attr,
             'ietf-network-topology:termination-point' => [
               { 'tp-id' => 'p1', 'mddo-topology:bgp-proc-termination-point-attributes' => tp_attr }
             ] }
    network = { 'network-id' => 'bgp_proc', 'network-types' => { 'mddo-topology:bgp-proc-network' => {} },
                'node' => [node] }
    validator.validate({ 'ietf-network:networks' => { 'network' => [network] } }).valid?
  end

  def statement(attr)
    valid?(node_attr: { 'policy' => [policy('statements' => [{ 'name' => '10' }.merge(attr)])] })
  end

  def policy(attr = {})
    { 'name' => 'p', 'default' => { 'actions' => [] } }.merge(attr)
  end

  def action(key, value)
    statement('actions' => [{ key => value }])
  end

  def condition(key, value)
    statement('conditions' => [{ key => value }])
  end

  def route_filter(attr)
    condition('route-filter', { 'prefix' => '10.0.0.0/8', 'length' => {} }.merge(attr))
  end

  it 'accepts the same actions repeatedly' do
    expect(statement('actions' => [{ 'apply' => 'a' }, { 'apply' => 'a' }])).to be(true)
  end

  it 'requires exactly one known keyword for an action and a condition' do
    expect(statement('actions' => [{ 'apply' => 'a', 'target' => 'accept' }])).to be(false)
    expect(statement('actions' => [{}])).to be(false)
    expect(statement('actions' => [{ 'unknown' => 'x' }])).to be(false)
    expect(statement('conditions' => [{}])).to be(false)
  end

  it 'identifies policies and statements by name' do
    expect(valid?(node_attr: { 'policy' => [policy] })).to be(true)
    expect(valid?(node_attr: { 'policy' => [policy] * 2 })).to be(false)
    statements = [{ 'name' => '10' }] * 2
    expect(valid?(node_attr: { 'policy' => [policy('statements' => statements)] })).to be(false)
  end

  it 'identifies sets and their entries by key' do
    {
      'community-set' => ['name', 'communities', { 'community' => '65000:1' }],
      'as-path-set' => ['group-name', 'as-path', { 'name' => 'a', 'pattern' => '.*' }]
    }.each do |set_key, (key, list, entry)|
      set = { key => 's', list => [entry] }
      expect(valid?(node_attr: { set_key => [set] })).to be(true)
      expect(valid?(node_attr: { set_key => [set] * 2 })).to be(false)
      expect(valid?(node_attr: { set_key => [set.merge(list => [entry] * 2)] })).to be(false)
    end
  end

  it 'does not check duplication of prefixes in a prefix-set' do
    set = ->(prefixes) { { 'prefix-set' => [{ 'name' => 's', 'prefixes' => prefixes }] } }
    entry = { 'prefix' => '10.0.0.0/8' }
    expect(valid?(node_attr: set.call([entry, entry,
                                       entry.merge('match-type' => 'exact', 'length' => {})]))).to be(true)
    expect(valid?(node_attr: { 'prefix-set' => set.call([])['prefix-set'] * 2 })).to be(false)
  end

  it 'checks entries of a prefix-set' do
    valid = lambda do |attr|
      valid?(node_attr: { 'prefix-set' => [{ 'name' => 's', 'prefixes' => [attr] }] })
    end
    entry = { 'prefix' => '10.0.0.0/8' }
    expect(valid.call(entry.merge('match-type' => 'upto', 'length' => { 'min' => -1, 'max' => 24 }))).to be(true)
    expect(valid.call({ 'match-type' => 'exact' })).to be(false)
    expect(valid.call(entry.merge('match-type' => 'other'))).to be(false)
    expect(valid.call(entry.merge('length' => { 'max' => 129 }))).to be(false)
  end

  it 'checks values of origin actions' do
    ['igp', 'egp', 'incomplete', ''].each { |v| expect(action('origin', v)).to be(true) }
    expect(action('origin', 'other')).to be(false)
  end

  it 'requires attributes of policies' do
    expect(valid?(node_attr: { 'policy' => [{ 'name' => 'p' }] })).to be(false)
    expect(route_filter({})).to be(true)
    expect(condition('route-filter', { 'prefix' => '10.0.0.0/8' })).to be(false)
    expect(condition('route-filter', { 'length' => {} })).to be(false)
    expect(condition('route-filter', {})).to be(false)
    expect(action('community', {})).to be(false)
    expect(action('as-path-prepend', [{}])).to be(false)
  end

  it 'checks enumerations of policies' do
    ['accept', 'reject', 'next term', 'next policy', ''].each { |v| expect(action('target', v)).to be(true) }
    ['set', 'add', 'delete', ''].each do |v|
      expect(action('community', { 'action' => v, 'name' => 'c' })).to be(true)
    end
    expect(action('community', { 'action' => 'remove', 'name' => 'c' })).to be(false)
    ['exact', 'orlonger', 'longer', 'upto', 'prefix-length-range', 'through', 'address-mask', ''].each do |v|
      expect(route_filter('match-type' => v)).to be(true)
      expect(condition('prefix-list-filter', { 'match-type' => v, 'prefix-list' => 'l' })).to be(true)
    end
    expect(route_filter('match-type' => 'other')).to be(false)
    expect(condition('prefix-list-filter', { 'match-type' => 'other' })).to be(false)
    %w[if elseif else].each { |v| expect(statement('if' => v)).to be(true) }
    expect(statement('if' => 'then')).to be(false)
  end

  it 'checks prefixes and ranges' do
    expect(route_filter('prefix' => '10.0.0.1')).to be(false)
    expect(route_filter('length' => { 'min' => -1, 'max' => 128 })).to be(true)
    expect(route_filter('length' => { 'min' => 129 })).to be(false)
    expect(valid?(tp_attr: { 'timer' => { 'restart-time' => -1 } })).to be(true)
    expect(valid?(tp_attr: { 'timer' => { 'restart-time' => -2 } })).to be(false)
  end

  it 'checks types of values' do
    expect(statement('actions' => [{ 'target' => 'drop' }])).to be(false)
    expect(valid?(node_attr: { 'confederation-id' => nil })).to be(false)
    expect(valid?(tp_attr: { 'local-as' => '65000' })).to be(false)
    expect(valid?(tp_attr: { 'remote-ip' => 'peer' })).to be(false)
  end

  it 'requires a pattern or a length for an as-path entry' do
    set = ->(entry) { { 'as-path-set' => [{ 'group-name' => 'g', 'as-path' => [{ 'name' => 'a' }.merge(entry)] }] } }
    expect(valid?(node_attr: set.call('pattern' => '.*'))).to be(true)
    expect(valid?(node_attr: set.call({}))).to be(false)
    expect(valid?(node_attr: set.call('pattern' => '.*', 'length' => { 'min' => 1 }))).to be(false)
  end
end

RSpec.describe 'constraints of bgp-as attributes' do
  let(:validator) { Topolint::Validator.new }

  def valid?(node_attr)
    node = { 'node-id' => 'as65000', 'mddo-topology:bgp-as-node-attributes' => node_attr }
    network = { 'network-id' => 'bgp_as', 'network-types' => { 'mddo-topology:bgp-as-network' => {} },
                'node' => [node] }
    validator.validate({ 'ietf-network:networks' => { 'network' => [network] } }).valid?
  end

  it 'checks the type of as-number' do
    expect(valid?({ 'as-number' => 65_000 })).to be(true)
    expect(valid?({ 'as-number' => -1 })).to be(true)
    expect(valid?({ 'as-number' => '65000' })).to be(false)
    expect(valid?({ 'as-number' => -2 })).to be(false)
  end
end
