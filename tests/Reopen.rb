# Run with /usr/bin/ruby tests/Reopen.rb on macOS.
require 'minitest/autorun'
require_relative '../src/bridge'

class ReopenTest < Minitest::Test
  class LocalBridge < Bridge
    def initialize(root)
      @root = root
      @settings = root.join('settings.json')
    end
    def config
      { 'share' => @root.join('share').to_s, 'vm' => 'test-vm' }
    end
    def viewer_bundle
      @root
    end
    def start(_vm); end
    def start_sync; end
    def launch_view(session, _display_name)
      File.write(session.join('test-live'), '')
      true
    end
    def focus_view(session)
      return :missing unless session.join('test-live').exist?
      File.write(@root.join('focused'), session.basename)
      :focused
    end
    def focus_native_view(session, relative)
      status = session.join('test-native-path')
      return :missing unless status.file?
      return :busy if status.read == 'busy'
      return :missing unless status.read == relative
      File.write(@root.join('focused'), session.basename)
      :focused
    end
  end

  def setup
    @root = Pathname.new(Dir.mktmpdir).realpath
    @registry = @root.join('edits').to_s
    @share = @root.join('share').tap(&:mkdir)
    @doc = @root.join('공동 문서.hwpx')
    @doc.write('original')
    @bridge = LocalBridge.new(@root)
  end

  def teardown
    FileUtils.remove_entry_secure(@root.to_s)
  end

  def sessions
    @share.join('Parallex View').children.sort
  end

  def edits
    Dir.glob(File.join(@registry, '*.json'))
  end

  def native_view(relative, parent: nil, family: 'hwp')
    id = SecureRandom.uuid
    view = @share.join('Parallex View', id)
    FileUtils.mkdir_p(view)
    request = { 'family' => family, 'session' => id }
    parent ? request['parentSession'] = parent : request['launchBlank'] = true
    view.join('request.json').write(JSON.generate(request))
    view.join('native-shared.json').write(JSON.generate(path: relative))
    view.join('test-native-path').write(relative)
    view
  end

  def test_finder_recognizes_each_saved_office_child_by_exact_path_and_family
    SaveSync.stub(:registry, @registry) do
      %w[docx xlsx pptx].each do |extension|
        family = SaveSync::FAMILIES.fetch("." + extension)
        first, second = %w[first second].map do |folder|
          file = @share.join(folder, "보고서." + extension)
          FileUtils.mkdir_p(file.dirname)
          file.write(folder)
          file
        end
        native_view(first.relative_path_from(@share).to_s, family: 'hwp', parent: SecureRandom.uuid)
        child = native_view(second.relative_path_from(@share).to_s, family: family, parent: SecureRandom.uuid)
        @bridge.enqueue([second])
        assert_equal child.basename.to_s, @root.join('focused').read
        @root.join('focused').delete
        count = sessions.size
        @bridge.enqueue([first])
        assert_equal count + 1, sessions.size
        refute @root.join('focused').exist?
      end
    end
  end

  def test_finder_recognizes_saved_blank_and_child_using_exact_live_relative_path
    SaveSync.stub(:registry, @registry) do
      files = %w[가/같은.hwpx 나/같은.hwpx 다/같은.hwpx].map do |name|
        file = @share.join(name)
        file.dirname.mkdir
        file.write(name)
        file
      end
      blank = native_view('가/같은.hwpx')
      child = native_view('나/같은.hwpx', parent: blank.basename.to_s)
      [blank, child].zip(files.take(2)).each do |view, file|
        @bridge.enqueue([file])
        assert_equal view.basename.to_s, @root.join('focused').read
      end
      assert_equal 2, sessions.size
      assert_empty edits
      @bridge.enqueue([files.last])
      assert_equal 3, sessions.size
      blank.join('test-native-path').write('busy')
      assert_raises(RuntimeError) { @bridge.enqueue([files.first]) }
      assert_equal 3, sessions.size
      blank.join('test-native-path').write('다른.hwpx')
      @bridge.enqueue([files.first])
      assert_equal 4, sessions.size
    end
  end

  def test_native_hints_require_correct_request_and_cannot_escape_the_share
    SaveSync.stub(:registry, @registry) do
      shared = @share.join(@doc.basename)
      shared.write('shared')
      linked = @share.join('link.hwpx')
      File.symlink(@doc, linked)
      native_view('../' + @doc.basename.to_s)
      native_view('link.hwpx')
      impostor = native_view(shared.basename.to_s)
      impostor.join('request.json').write(JSON.generate(session: impostor.basename.to_s, family: 'hwp'))
      @bridge.enqueue([shared, linked])
      assert_equal 5, sessions.size
      assert_equal 1, edits.size
      refute @root.join('focused').exist?
    end
  end

  def test_simultaneous_opens_do_not_duplicate_work_or_windows
    SaveSync.stub(:registry, @registry) do
      pids = 3.times.map { fork { @bridge.enqueue([@doc]); exit! 0 } }
      assert pids.all? { |pid| Process.wait2(pid).last.success? }
      assert_equal 1, edits.size
      assert_equal 1, sessions.size
      assert_equal sessions.first.basename.to_s, @root.join('focused').read
    end
  end

  def test_closed_window_reuses_current_guest_copy_but_respects_newer_mac_original
    SaveSync.stub(:registry, @registry) do
      @bridge.enqueue([@doc])
      initial = sessions.first
      initial.join('closed').write('')
      @bridge.enqueue([@doc])
      second = (sessions - [initial]).fetch(0)
      assert_equal 1, edits.size
      assert_equal initial.basename.to_s, JSON.parse(second.join('request.json').read)['editSession']
      second.join('closed').write('')
      @doc.write('changed by Mac')
      @bridge.enqueue([@doc])
      assert_equal 2, edits.size
      stages = edits.map { |e| File.read(JSON.parse(File.read(e)).fetch('stage')) }
      assert_includes stages, 'changed by Mac'
    end
  end

  def test_reopen_after_save_as_focuses_the_chosen_destination_only
    SaveSync.stub(:registry, @registry) do
      @bridge.enqueue([@doc])
      first = sessions.first
      destination = @root.join('다른 이름.hwpx')
      destination.write('new version')
      first.join('working-name').write(destination.basename.to_s)
      record = JSON.parse(File.read(edits.first))
      record['saveAs'] = { 'new-name' => { 'name' => destination.basename.to_s, 'source' => destination.to_s,
                                           'base' => Digest::SHA256.file(destination).hexdigest } }
      File.write(edits.first, JSON.generate(record))
      @bridge.enqueue([destination])
      assert_equal [first], sessions
      assert_equal first.basename.to_s, @root.join('focused').read
      @bridge.enqueue([@doc])
      assert_equal 2, edits.size
      assert_equal 2, sessions.size
      @bridge.enqueue([destination])
      assert_equal first.basename.to_s, @root.join('focused').read
      first.join('closed').write('')
      before = sessions
      @bridge.enqueue([destination])
      next_view = (sessions - before).fetch(0)
      request = JSON.parse(next_view.join('request.json').read)
      assert_equal first.basename.to_s, request['editSession']
      assert_equal destination.basename.to_s, request['title']
      job = JSON.parse(@share.join('Parallex Edit Inbox', "#{next_view.basename}.json").read)
      assert_equal first.basename.to_s, job['editSession']
      assert_equal destination.basename.to_s, job['workingName']
      assert_equal record['saveAs']['new-name']['base'], job['baseline']
      assert_equal 2, edits.size
    end
  end

  def test_equivalent_korean_spellings_focus_the_open_view
    SaveSync.stub(:registry, @registry) do
      alias_path = Pathname.new(@doc.to_s.unicode_normalize(:nfd))
      skip 'requires a normalization-insensitive filesystem' unless alias_path.file?
      @bridge.enqueue([@doc])
      @bridge.enqueue([alias_path])
      assert_equal 1, sessions.size
      assert_equal sessions.first.basename.to_s, @root.join('focused').read
    end
  end

  def test_moved_original_reopens_existing_view_and_ignores_replacement_at_old_path
    SaveSync.stub(:registry, @registry) do
      @bridge.enqueue([@doc])
      original_view = sessions.first
      target = @root.join('다른 위치').tap(&:mkdir).join('새 이름.hwpx')
      File.rename(@doc, target)
      @doc.write('a different file at the previous path')
      @bridge.enqueue([target])
      assert_equal [original_view], sessions
      assert_equal original_view.basename.to_s, @root.join('focused').read
      @bridge.enqueue([@doc])
      assert_equal 2, sessions.size
    end
  end

  def test_finder_routes_spreadsheets_and_presentations_to_their_own_windows
    SaveSync.stub(:registry, @registry) do
      files=%w[예산.xlsx 예전.XLS 발표자료.pptx 예전.PPT].map { |n| @root.join(n) }
      files.each { |path| path.write(path.basename.to_s) }
      @bridge.enqueue(files)
      requests=sessions.map { |dir| JSON.parse(dir.join('request.json').read) }
      assert_equal({'예산.xlsx'=>'excel','예전.XLS'=>'excel','발표자료.pptx'=>'powerpoint','예전.PPT'=>'powerpoint'},
                   requests.map { |r| [r['title'],r['family']] }.to_h)
      @bridge.enqueue([files.first])
      assert_equal 4, sessions.size
      assert_equal 4, edits.size
    end
  end

  def test_similar_names_and_shared_paths_keep_their_own_views
    SaveSync.stub(:registry, @registry) do
      shared = @share.join(@doc.basename)
      shared.write('other')
      @bridge.enqueue([@doc, shared])
      assert_equal 2, sessions.size
      assert_equal 1, edits.size
      @bridge.enqueue([shared])
      case_id = @root.join('focused').read
      @bridge.enqueue([@doc])
      refute_equal case_id, @root.join('focused').read
      assert_equal 2, sessions.size
    end
  end

  def test_shared_word_uses_a_local_working_copy_and_saves_to_the_same_mac_file
    SaveSync.stub(:registry, @registry) do
      original = @share.join('보고서.docx')
      original.write('original')
      @bridge.enqueue([original])
      assert_equal 1, edits.size
      entry = JSON.parse(File.read(edits.first))
      assert_equal original.to_s, entry.fetch('source')
      stage = Pathname.new(entry.fetch('stage'))
      assert_equal 'Parallex Documents', stage.relative_path_from(@share).each_filename.first
      assert_equal 'original', stage.read
      digest = Digest::SHA256.hexdigest('edited')
      stage.dirname.join("#{digest}.bin").write('edited')
      stage.dirname.join('latest.txt').write(digest)
      SaveSync.apply(edits.first)
      assert_equal 'edited', original.read
      @bridge.enqueue([original])
      assert_equal 1, sessions.size
      assert_equal 1, edits.size
    end
  end

  def test_running_legacy_view_is_adopted
    SaveSync.stub(:registry, @registry) do
      @bridge.enqueue([@doc])
      initial = sessions.first
      Dir.glob(@root.join('OpenDocuments', '*', '*.json')).each { |f| File.unlink(f) }
      request = JSON.parse(initial.join('request.json').read)
      request.delete('editSession')
      initial.join('request.json').write(JSON.generate(request))
      @bridge.enqueue([@doc])
      assert_equal initial.basename.to_s, @root.join('focused').read
      assert_equal [initial], sessions
    end
  end

  def test_shared_document_over_webdav_limit_opens_from_a_verified_local_copy
    SaveSync.stub(:registry, @registry) do
      original = @share.join('연차 보고서.hwp')
      File.open(original, 'wb') { |file| file.truncate(50_000_001) }
      @bridge.enqueue([original])
      registry = JSON.parse(File.read(edits.fetch(0)))
      view = sessions.fetch(0)
      job = JSON.parse(@share.join('Parallex Edit Inbox', "#{view.basename}.json").read)
      assert_equal original.to_s, registry.fetch('source')
      assert_equal Digest::SHA256.file(original).hexdigest, job.fetch('baseline')
      assert_equal registry.fetch('base'), job.fetch('baseline')
      assert_equal registry.fetch('stage'), @share.join(job.fetch('path')).to_s
    end
  end

  def test_user_retry_requeues_a_failed_open_in_the_same_view
    SaveSync.stub(:registry, @registry) do
      @bridge.enqueue([@doc])
      view = sessions.first
      job = @share.join('Parallex Edit Inbox', "#{view.basename}.json")
      failed = job.sub_ext('.failed')
      job.delete
      failed.write('guest rejected this request')
      @bridge.enqueue([@doc])
      assert_equal [view], sessions
      refute failed.exist?
      assert_equal view.basename.to_s, JSON.parse(job.read)['editSession']
    end
  end
end
