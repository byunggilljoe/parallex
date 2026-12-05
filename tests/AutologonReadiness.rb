require 'minitest/autorun'
require_relative '../src/management'

class AutologonReadinessTest < Minitest::Test
  class Manager < Management
    attr_reader :launches
    attr_accessor :reply, :timeout

    def initialize(ctl)
      @ctl = ctl
      @launches = 0
      @reply = 'opened'
      @timeout = 3
    end

    def config
      { 'vm' => 'test-vm' }
    end

    def guest(_script)
      @launches += 1
      @reply
    end

    private def wait_for_autologon_guest(vm)
      super(vm, timeout: @timeout, retry_delay: 0.01)
    end
  end

  def setup
    @dir = Dir.mktmpdir('parallex-readiness-')
    @ctl = File.join(@dir, 'utmctl')
    @calls = File.join(@dir, 'probes')
    @manager = Manager.new(@ctl)
  end

  def teardown
    FileUtils.remove_entry_secure(@dir)
  end

  def install_probe(body)
    File.write(@ctl, <<~SH)
      #!/bin/sh
      test "$*" = 'exec test-vm --cmd cmd.exe /d /c exit 0' || exit 2
      cd "$(dirname "$0")" || exit 2
      echo $$ >> probes
      #{body}
    SH
    File.chmod(0o700, @ctl)
  end

  def test_guest_becomes_ready_after_boot_and_one_setup_dialog_opens
    install_probe('test "$(wc -l < probes)" -ge 2')
    assert_equal 'opened', @manager.open_autologon
    assert_equal 2, File.readlines(@calls).size
    assert_equal 1, @manager.launches
  end

  def test_hung_readiness_probe_is_reaped_and_setup_never_runs
    install_probe('exec /bin/sleep 60')
    @manager.timeout = 1.5
    ParallexLanguage.stub(:current, 'en') do
      error = assert_raises(RuntimeError) { @manager.open_autologon }
      assert_match(/Windows Guest Tools/, error.message)
    end
    assert_equal 0, @manager.launches
    assert_raises(Errno::ESRCH) { Process.kill(0, Integer(File.read(@calls))) }
  end

  def test_setup_errors_after_readiness_do_not_repeat_the_launch
    install_probe('exit 0')
    @manager.reply = 'sign-in-required'
    ParallexLanguage.stub(:current, 'en') do
      error = assert_raises(RuntimeError) { @manager.open_autologon }
      assert_match(/Sign in to Windows/, error.message)
    end
    assert_equal 1, @manager.launches
    assert_equal 1, File.readlines(@calls).size
  end

  def test_status_does_not_wake_a_paused_vm
    status = ->(*args) { assert_equal ['status', 'test-vm'], args; 'paused' }
    ParallexLanguage.stub(:current, 'en') do
      @manager.stub(:utm, status) { assert_match(/resume Windows/, @manager.autologon_status) }
    end
    assert_equal 0, @manager.launches
  end

  def test_status_reports_the_guest_setting
    ParallexLanguage.stub(:current, 'en') do
      @manager.stub(:utm, 'started') do
        @manager.reply = 'off'
        assert_match(/is off/, @manager.autologon_status)
        @manager.reply = 'on'
        assert_match(/is enabled/, @manager.autologon_status)
        @manager.reply = ''
        assert_raises(RuntimeError) { @manager.autologon_status }
      end
    end
  end
end
