require 'minitest/autorun'
require 'json'
require_relative '../src/language'

class LocaleCatalogsTest < Minitest::Test
  class UniqueKeys < Hash
    def []=(key, value)
      raise ArgumentError, "Repeated translation: #{key}" if key?(key)
      super
    end
  end

  def test_all_translations_have_the_same_keys_and_format_arguments
    locale_root = File.expand_path('../resources/locales', __dir__)
    locales = ParallexLanguage::SUPPORTED - %w[en ko]
    %w[panels helpers viewer].each do |domain|
      reference = nil
      locales.each do |locale|
        file = File.join(locale_root, locale, "#{domain}.json")
        catalog = JSON.parse(File.read(file, encoding: 'UTF-8'), object_class: UniqueKeys)
        keys = catalog.keys.sort
        refute_empty keys, file
        reference ||= keys
        assert_equal reference, keys, file
        catalog.each do |key, value|
          label = "#{domain}/#{locale}: #{key}"
          assert_kind_of String, value, label
          refute_empty value.strip, label
          # Native and Ruby templates use ordered printf arguments. The web
          # panels use named arguments, which translators can reorder.
          assert_equal key.scan(/%(?:[.\d]*[a-zA-Z@]+|%)/), value.scan(/%(?:[.\d]*[a-zA-Z@]+|%)/), label
          assert_equal key.scan(/\{\w+\}/).sort, value.scan(/\{\w+\}/).sort, label
        end
      end
    end
  end
end
