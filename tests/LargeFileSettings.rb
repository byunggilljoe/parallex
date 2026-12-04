require 'minitest/autorun'
require_relative '../src/management'

class LargeFileSettingsTest < Minitest::Test
  def setup
    @share = Dir.mktmpdir('parallex-settings-')
    @manager = Management.new
    share = @share
    @manager.define_singleton_method(:config) { { 'share' => share } }
    @marker = File.join(@share, Management::LARGE_FILE_PREFERENCE)
  end

  def teardown
    FileUtils.remove_entry_secure(@share)
  end

  def test_default_and_rejected_selection_preserve_current_state
    assert_equal 'stream', @manager.large_file_mode
    refute File.exist?(@marker)
    @manager.stub(:large_file_limit, 50_000_000) do
      assert_raises(RuntimeError) { @manager.large_file_mode('windows') }
    end
    refute File.exist?(@marker)
    assert_raises(RuntimeError) { @manager.large_file_mode('unknown') }
    File.binwrite(@marker, "windows\ninvalid")
    assert_equal 'stream', @manager.large_file_mode
  end

  def test_switch_and_restore_with_a_configured_windows_limit
    @manager.stub(:large_file_limit, 1_000_000_000) { @manager.large_file_mode('windows') }
    assert_equal "windows\n", File.binread(@marker)
    assert_equal 'windows', @manager.large_file_mode
    @manager.large_file_mode('stream')
    assert_equal 'stream', @manager.large_file_mode
  end

  def test_script_export_is_repeatable_and_leaves_the_preference_alone
    script = @manager.export_large_file_script
    bundled = File.join(@manager.windows_resources, Management::WEBCLIENT_SCRIPT)
    assert_equal File.binread(bundled), File.binread(script)
    assert_equal script, @manager.export_large_file_script
    refute File.exist?(@marker)
    File.binwrite(script, 'existing file')
    assert_raises(RuntimeError) { @manager.export_large_file_script }
    assert_equal 'existing file', File.binread(script)
  end
end
