require 'minitest/autorun'
require 'tmpdir'
require 'open3'
require_relative '../src/language'

class LanguageTest < Minitest::Test
  CASES = {
    %w[fr-FR ja-JP en-GB] => 'ja',
    %w[ko_KR ja-JP] => 'ko',
    %w[en-AU ko-KR] => 'en',
    %w[es-419 en-US] => 'es',
    %w[de-CH es-MX] => 'de',
    %w[zh-Hans-HK] => 'zh-Hans',
    %w[zh-Hant-CN] => 'zh-Hant',
    %w[zh-HK] => 'zh-Hant',
    %w[zh_TW] => 'zh-Hant',
    %w[zh-MO] => 'zh-Hant',
    %w[zh-SG] => 'zh-Hans',
    %w[zh-CN] => 'zh-Hans',
    %w[zh] => 'zh-Hans',
    %w[zh-CN-x-hant] => 'zh-Hans',
    %w[fr-CA it-IT] => 'en'
  }.freeze

  def test_native_and_ruby_resolution_and_persisted_choices
    Dir.mktmpdir do |dir|
      probe = File.join(dir, 'language-probe')
      source = File.join(dir, 'probe.m')
      File.write(source, <<~OBJC)
        #import "Language.h"
        int main(int argc, const char **argv) {
          @autoreleasepool {
            if (argc == 3 && !strcmp(argv[1], "set"))
              return PXSetLanguageSetting([NSString stringWithUTF8String:argv[2]]) ? 0 : 1;
            printf("%s %s", PXLanguageSetting().UTF8String, PXLanguage().UTF8String);
            return 0;
          }
        }
      OBJC
      src = File.expand_path('../src', __dir__)
      assert system('xcrun', 'clang', '-fobjc-arc', '-framework', 'Foundation', "-I#{src}", source, '-o', probe)
      env = { 'HOME' => dir }
      read = ->(*args) { Open3.capture2e(env, probe, *args).first }
      CASES.each do |identifiers, expected|
        assert_equal expected, ParallexLanguage.match(identifiers), identifiers.inspect
        assert_equal "system #{expected}", read.call('-AppleLanguages', "(#{identifiers.join(', ')})"), identifiers.inspect
      end
      prefs = ['-AppleLanguages', '(ja-JP, ko-KR, en-US)']
      ParallexLanguage::SUPPORTED.each do |choice|
        assert system(env, probe, 'set', choice)
        assert_equal "#{choice} #{choice}", read.call(*prefs)
        assert_equal choice, Open3.capture2e(env, '/usr/bin/ruby', File.join(src, 'language.rb')).first.strip
      end
      refute system(env, probe, 'set', 'invalid')
      previous = ParallexLanguage::SUPPORTED.last
      assert_equal "#{previous} #{previous}", read.call(*prefs)
      assert system(env, probe, 'set', 'system')
      assert_equal 'system ja', read.call(*prefs)
    end
  end
end
