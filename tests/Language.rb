require 'minitest/autorun'
require 'tmpdir'
require 'open3'
require_relative '../src/language'

class LanguageTest < Minitest::Test
  def test_supported_languages_follow_user_order
    assert_equal 'ko', ParallexLanguage.match(%w[ja-JP ko_KR en-US])
    assert_equal 'en', ParallexLanguage.match(%w[fr-FR en-GB ko-KR])
    assert_equal 'en', ParallexLanguage.match(%w[de-DE ja-JP])
  end

  def test_native_choice_is_persistent_and_shared_with_ruby_helpers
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
      prefs = ['-AppleLanguages', '(ja-JP, ko-KR, en-US)']
      assert_equal 'system ko', read.call(*prefs)
      assert_equal 'system en', read.call('-AppleLanguages', '(fr-CA, it-IT)')
      %w[en ko].each do |choice|
        assert system(env, probe, 'set', choice)
        assert_equal "#{choice} #{choice}", read.call(*prefs)
        assert_equal choice, Open3.capture2e(env, '/usr/bin/ruby', File.join(src, 'language.rb')).first.strip
      end
      refute system(env, probe, 'set', 'invalid')
      assert_equal 'ko ko', read.call(*prefs)
      assert system(env, probe, 'set', 'system')
      assert_equal 'system en', read.call('-AppleLanguages', '(en-US, ko-KR)')
    end
  end
end
