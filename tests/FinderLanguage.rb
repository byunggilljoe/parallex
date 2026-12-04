require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require 'securerandom'
require 'json'

class FinderLanguageTest < Minitest::Test
  def test_standalone_droplet_loads_resources_for_each_language
    root = File.expand_path('..', __dir__)
    Dir.mktmpdir('parallex-finder-language-') do |dir|
      app = File.join(dir, 'Test.app')
      src = File.read(File.join(root, 'src/App.applescript'))
      # Exercise the Finder open event without opening any real VM or dialogs.
      # Each test document contains a locale. Its sibling .out is the observed UI text.
      handler = <<~'APPLESCRIPT'
        on open incomingFiles
          repeat with doc in incomingFiles
            set inputPath to POSIX path of doc
            try
              my resourceCommand("select-language.rb", {inputPath})
              my refreshLanguage()
              set resultText to my windowsStatusMessage("paused")
            on error errText number errCode
              set resultText to (errCode as text) & " " & errText
            end try
            do shell script "/usr/bin/printf %s " & quoted form of resultText & " > " & quoted form of (inputPath & ".out")
          end repeat
        end open
      APPLESCRIPT
      src = src.sub("on run\n\tmy showControlPanel()\nend run", "on run\nend run")
      src = src.sub(/on open incomingFiles\n.*?^end open$/m) { handler }
      source = File.join(dir, 'Probe.applescript')
      File.write(source, src)
      assert system('/usr/bin/osacompile', '-o', app, source)

      resources = File.join(app, 'Contents/Resources')
      prefs = File.join(dir, 'Library/Application Support/Parallex/language')
      FileUtils.mkdir_p(File.dirname(prefs))
      File.write(File.join(resources, 'select-language.rb'), "File.write(#{prefs.dump}, File.read(ARGV.fetch(0)))")
      language = File.read(File.join(root, 'src/language.rb'))
      File.write(File.join(resources, 'language.rb'), "ENV['HOME'] = #{dir.dump}\n" + language)
      FileUtils.cp_r(File.join(root, 'resources/locales'), resources)
      assert system('/usr/bin/plutil', '-replace', 'CFBundleIdentifier', '-string',
                    "local.parallex.findertest.#{SecureRandom.hex(6)}", File.join(app, 'Contents/Info.plist'))
      assert system('/usr/bin/codesign', '--force', '--sign', '-', app)

      cases = { 'ko' => 'Windows가 일시 정지되어 있어요.', 'en' => 'Windows is paused.' }
      %w[zh-Hans zh-Hant ja es de].each do |locale|
        catalog = JSON.parse(File.read(File.join(resources, 'locales', locale, 'helpers.json')))
        cases[locale] = catalog.fetch('Windows is paused.')
      end
      inputs = cases.keys.map do |locale|
        input = File.join(dir, "#{locale}.hwpx")
        File.write(input, locale)
        input
      end
      assert system('/usr/bin/open', '-n', '-a', app, *inputs)
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 20
      inputs.zip(cases.values).each do |input, expected|
        output = input + '.out'
        sleep 0.1 until File.size?(output) || Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
        assert File.size?(output), "The Finder handler did not publish a result for #{File.basename(input)}"
        assert_equal expected, File.read(output), File.basename(input)
      end
    end
  end
end
