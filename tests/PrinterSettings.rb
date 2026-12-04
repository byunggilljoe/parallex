# /usr/bin/ruby tests/PrinterSettings.rb
require 'minitest/autorun'
require_relative '../src/management'

class PrinterSettingsTest < Minitest::Test
  def setup
    @manager = Management.new
    @payloads = []
    payloads = @payloads
    @manager.define_singleton_method(:guest) do |script|
      encoded = script.match(/FromBase64String\('([^']+)'\)/)[1]
      payloads << JSON.parse(Base64.strict_decode64(encoded))
    end
    @manager.define_singleton_method(:printer_queues) { { '연구실' => 'ipp://print.example/ipp/printer-a' } }
    @manager.define_singleton_method(:default_printer) { '연구실' }
  end

  def test_connecting_even_the_mac_default_does_not_change_the_windows_default
    @manager.connect_printer('연구실')
    assert_equal({ 'name'=>'Parallex - 연구실', 'uri'=>'ipp://print.example/ipp/printer-a', 'default'=>false }, @payloads.last)
    @manager.sync_default_printer
    assert_equal true, @payloads.last['default']
  end

  def test_missing_default_or_unselected_queue_performs_no_guest_operation
    @manager.define_singleton_method(:default_printer) { nil }
    assert_raises(RuntimeError) { @manager.sync_default_printer }
    assert_raises(RuntimeError) { @manager.connect_printer('삭제된 프린터') }
    assert_empty @payloads
  end
end
