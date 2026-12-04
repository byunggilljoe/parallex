# encoding: UTF-8
require 'open3'

module ParallexLanguage
  def self.match(preferences)
    preferences.each do |identifier|
      code = identifier.to_s.split(/[-_]/, 2).first.to_s.downcase
      return code if %w[ko en].include?(code)
    end
    'en'
  end

  def self.system_language
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return @system if @system && now < @refresh_at
    output, status = Open3.capture2e('/usr/bin/defaults', 'read', '-g', 'AppleLanguages')
    @refresh_at = now + 10
    @system = match(status.success? ? output.scan(/[a-zA-Z]+(?:[-_][a-zA-Z0-9]+)*/) : [])
  rescue SystemCallError
    'en'
  end

  def self.current
    preference = File.binread(File.expand_path('~/Library/Application Support/Parallex/language'), 16).strip
    %w[ko en].include?(preference) ? preference : system_language
  rescue SystemCallError
    system_language
  end

  def self.t(korean, english)
    current == 'ko' ? korean : english
  end
end

puts ParallexLanguage.current if $PROGRAM_NAME == __FILE__
