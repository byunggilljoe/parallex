require 'minitest/autorun'
require 'tmpdir'
require_relative '../src/power'

class IdlePowerTest < Minitest::Test
  class Simulated < IdlePower
    attr_accessor :clock, :windows, :utm_active, :vm, :pause_count, :workers
    def now; @clock; end
    def ensure_worker; @workers += 1; end
    def window_count(_config); @windows; end
    def utm_active?; @utm_active; end
    def vm_status(_config); @vm; end
    def suspend_vm(_config); @pause_count += 1; true; end
  end

  def setup
    @root = Dir.mktmpdir('parallex-power-')
    @share = File.join(@root, 'Shared')
    Dir.mkdir(@share)
    @share = File.realpath(@share)
    @cfg = { 'vm' => 'test-vm', 'share' => File.realpath(@share) }
    @settings = File.join(@root, 'settings.json')
    File.write(@settings, JSON.generate(@cfg))
    @power = Simulated.new(@settings)
    @power.clock = 5.0
    @power.windows = 0
    @power.utm_active = false
    @power.vm = 'started'
    @power.pause_count = @power.workers = 0
  end

  def teardown
    FileUtils.remove_entry_secure(@root)
  end

  def tick(seconds = 0)
    @power.clock += seconds
    @power.tick(@power.state, @cfg)
  end

  def requests
    Dir.glob(File.join(@share, 'Parallex Power', 'drain-*.request'))
  end

  def acknowledge(req = requests.fetch(0))
    ticket = File.basename(req)[6...-8]
    File.write(req.sub(/request\z/, 'ready'), ticket)
  end

  def test_exact_guest_ack_required_and_timer_resets_for_open_or_unverifiable_windows
    assert @power.enabled?
    assert_equal :opened, @power.with_document(@cfg) { :opened }
    @power.windows = 1
    assert_equal :waiting, tick
    @power.clock += 80
    @power.windows = 0
    tick
    tick(59)
    assert_empty requests
    tick(1)
    original = requests.fetch(0)
    File.write(original.sub(/request\z/, 'ready'), 'wrong')
    assert_equal :waiting, tick
    @power.windows = nil
    tick
    assert_empty requests
    @power.windows = 0
    tick
    tick(60)
    refute_equal original, requests.fetch(0)
    acknowledge
    assert_equal :stop, tick
    assert_equal 1, @power.pause_count
  end

  def test_incomplete_helper_times_out_and_retries_without_pausing
    @power.adopt
    tick
    tick(60)
    first = requests.fetch(0)
    ParallexLanguage.stub(:current, 'ko') { assert_match(/도우미/, @power.status) }
    ParallexLanguage.stub(:current, 'en') { assert_match(/document helpers/, @power.status) }
    tick(IdlePower::DRAIN_TIMEOUT)
    refute_equal first, requests.fetch(0)
    refute File.exist?(first)
    assert_equal 0, @power.pause_count
  end

  def test_transfer_markers_block_suspend_until_new_ack
    @power.enable(true)
    tick
    tick(60)
    acknowledge
    queue = File.join(@share, 'Parallex Edit Inbox')
    Dir.mkdir(queue)
    job = File.join(queue, SecureRandom.uuid + '.json')
    File.write(job, '{}')
    assert_equal :waiting, tick
    assert_equal 0, @power.pause_count
    ParallexLanguage.stub(:current, 'ko') { assert_match(/문서 저장/, @power.status) }
    ParallexLanguage.stub(:current, 'en') { assert_match(/saving to your Mac/, @power.status) }
    assert_empty requests
    File.unlink(job)
    tick; tick(60); acknowledge
    assert_equal :stop, tick
  end

  def test_late_guest_publication_and_save_as_require_mac_commit
    stage = File.join(@cfg.fetch('share'), 'Parallex Documents', 'open-a', 'doc.hwpx')
    folder = File.dirname(stage)
    FileUtils.mkdir_p(folder)
    edits = File.join(@root, 'Edits')
    Dir.mkdir(edits)
    record = File.join(edits, SecureRandom.uuid + '.json')
    entry = { 'stage' => stage }
    File.write(record, JSON.generate(entry))
    start = Time.now.to_f - 20
    marker = File.join(folder, 'latest.txt')
    File.write(marker, 'a' * 64)
    assert @power.pending_work?(@share, start)
    entry['applied'] = 'a' * 64
    File.write(record, JSON.generate(entry))
    refute @power.pending_work?(@share, start)
    key = 'b' * 64
    File.write(File.join(folder, "save-as-#{key}.json"), JSON.generate(hash: 'c' * 64))
    assert @power.pending_work?(@share, start)
    entry['saveAs'] = { key => { 'applied' => 'c' * 64 } }
    File.write(record, JSON.generate(entry))
    refute @power.pending_work?(@share, start)
    upload = File.join(folder, 'upload-test.tmp')
    File.write(upload, '')
    assert @power.pending_work?(@share, start)
    File.utime(start - 30, start - 30, upload)
    refute @power.pending_work?(@share, start)
  end

  def test_damaged_local_preference_does_not_break_document_opening
    File.write(File.join(@root, 'idle-power.json'), '{')
    assert_equal :opened, @power.with_document(@cfg) { :opened }
    refute @power.enabled?
    @power.enable(true)
    assert @power.enabled?
  end

  def test_manual_action_disarms_and_only_new_document_or_explicit_setting_rearms
    @power.adopt
    assert @power.state['lease']
    assert_equal :selected, @power.manual! { :selected }
    assert_nil @power.state['lease']
    @power.adopt
    assert_nil @power.state['lease']
    @power.enable(true)
    assert @power.state['lease']
    @power.enable(false)
    @power.with_document(@cfg) { true }
    refute @power.enabled?
    assert_nil @power.state['lease']
    @power.enable(true)
    @power.manual!
    @power.with_document(@cfg) { true }
    assert @power.state['lease']
  end

  def test_reconnection_updates_vm_identity_before_home_can_adopt
    @power.adopt
    next_cfg = @cfg.merge('vm' => 'other-vm')
    @power.manual! { File.write(@settings, JSON.generate(next_cfg)) }
    assert_equal next_cfg, @power.state['seen']
    @power.adopt
    assert_nil @power.state['lease']
  end

  def test_utm_in_foreground_postpones_and_already_paused_vm_is_left_alone
    @power.adopt
    tick
    @power.utm_active = true
    assert_equal :waiting, tick(60)
    assert_empty requests
    @power.vm = 'paused'
    assert_equal :stop, tick(60)
    assert_equal 0, @power.pause_count
  end
end
