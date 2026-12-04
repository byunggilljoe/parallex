# encoding: UTF-8
require 'open3'
require 'json'

module ParallexLanguage
  SUPPORTED = %w[ko en zh-Hans zh-Hant ja es de].freeze

  def self.match(preferences)
    preferences.each do |identifier|
      parts = identifier.to_s.downcase.split(/[-_]/).take_while { |part| part.size != 1 }
      code = parts.first
      if code == 'zh'
        script = parts.find { |part| %w[hans hant].include?(part) }
        traditional = script ? script == 'hant' : !(parts & %w[tw hk mo]).empty?
        return traditional ? 'zh-Hant' : 'zh-Hans'
      end
      return code if SUPPORTED.include?(code)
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
    SUPPORTED.include?(preference) ? preference : system_language
  rescue SystemCallError
    system_language
  end

  def self.messages(code)
    @catalogs ||= {}
    @catalogs[code] ||= begin
      folder = File.join(__dir__, 'locales')
      folder = File.expand_path('../resources/locales', __dir__) unless File.directory?(folder)
      %w[panels viewer helpers].each_with_object({}) do |domain, catalog|
        path = File.join(folder, code, "#{domain}.json")
        catalog.merge!(JSON.parse(File.read(path, encoding: 'UTF-8'))) if File.file?(path)
      end
    end
  end

  def self.t(korean, english, *values)
    code = current
    text = case code
           when 'ko' then korean
           when 'en' then english
           else messages(code).fetch(english, english)
           end
    values.empty? ? text : format(text, *values)
  end
end

puts ParallexLanguage.current if $PROGRAM_NAME == __FILE__
