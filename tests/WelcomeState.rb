require 'minitest/autorun'
require_relative '../src/management'

class WelcomeStateTest < Minitest::Test
  def setup
    @home = Dir.mktmpdir('parallex-welcome-')
    @settings = File.join(@home, 'Parallex', 'settings.json')
    @manager = Management.new
    @manager.instance_variable_set(:@settings, @settings)
  end

  def teardown
    FileUtils.remove_entry_secure(@home)
  end

  def configure
    FileUtils.mkdir_p(File.dirname(@settings))
    File.write(@settings, JSON.generate(vm: 'test-vm', share: '/external/share'))
  end

  def test_new_install_can_return_to_guide_or_skip_to_menu
    2.times { assert_equal 'new', @manager.welcome_state }
    refute File.exist?(File.dirname(@settings))
    @manager.dismiss_welcome
    assert_equal 'seen', @manager.welcome_state
    refute File.exist?(@settings)
    configure
    assert_equal 'configured', @manager.welcome_state
  end

  def test_configured_install_goes_straight_to_menu_without_contacting_vm
    configure
    before = File.binread(@settings)
    @manager.dismiss_welcome
    assert_equal 'configured', @manager.welcome_state
    assert_equal before, File.binread(@settings)
    assert_equal ['settings.json'], Dir.children(File.dirname(@settings))
  end

  def test_incomplete_connection_can_be_set_up_again
    FileUtils.mkdir_p(File.dirname(@settings))
    ['{', 'null', '{"vm":"test-vm"}'].each do |invalid|
      File.write(@settings, invalid)
      assert_equal 'new', @manager.welcome_state
      assert_equal invalid, File.read(@settings)
    end
  end
end
