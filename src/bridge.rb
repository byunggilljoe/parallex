# encoding: UTF-8
require_relative 'language'
require 'json'
require 'fileutils'
require 'open3'
require 'securerandom'
require 'pathname'
require 'tmpdir'
require_relative 'sync'
require_relative 'power'

class Bridge
  def initialize
    @settings = File.expand_path('~/Library/Application Support/Parallex/settings.json')
    @ctl = ['/Applications', File.expand_path('~/Applications')].map do |dir|
      File.join(dir, 'UTM.app/Contents/MacOS/utmctl')
    end.find { |path| File.executable?(path) }
  end

  def utm(*args)
    raise ParallexLanguage.t('응용 프로그램 폴더에 UTM을 설치해 주세요.', 'Install UTM in your Applications folder.') unless @ctl
    out, err, status = Open3.capture3(@ctl, *args)
    raise [err.strip, out.strip].reject(&:empty?).join("\n") unless status.success?
    out.strip
  end

  def config
    raise ParallexLanguage.t('먼저 가상 머신과 공유 폴더를 연결해 주세요.', 'Connect a virtual machine and a shared folder first.') unless File.file?(@settings)
    JSON.parse(File.read(@settings))
  end

  def connect(uuid, share)
    utm('status', uuid)
    root = File.realpath(share)
    raise ParallexLanguage.t('폴더를 선택해 주세요.', 'Choose a folder.') unless File.directory?(root)
    FileUtils.mkdir_p(File.dirname(@settings), mode: 0700)
    idle_power.manual! do
      atomic_write(@settings, JSON.generate(vm: uuid, share: root))
    end
  end

  def idle_power
    @idle_power ||= IdlePower.new(@settings)
  end

  def with_document_vm(cfg)
    idle_power.with_document(cfg) do
      start(cfg.fetch('vm'))
      yield
    end
  end

  def manual_vm(start_if_stopped: false)
    idle_power.manual!
    vm = config.fetch('vm')
    start(vm) if start_if_stopped || %w[paused pausing].include?(utm('status', vm))
    vm
  end

  def atomic_write(path, data)
    temp = "#{path}.#{SecureRandom.uuid}.tmp"
    File.open(temp, 'wx', 0600) { |f| f.write(data) }
    File.rename(temp, path)
  ensure
    File.unlink(temp) if temp && File.exist?(temp)
  end

  def start(vm)
    status = utm('status', vm)
    # A document can be reopened while UTM is finishing its suspend request.
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 15
    while status == 'pausing' && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
      sleep 0.2
      status = utm('status', vm)
    end
    case status
    when 'started', 'starting', 'resuming' then return
    when 'stopped', 'paused' then utm('start', vm)
    else raise ParallexLanguage.t("현재 VM 상태는 #{status}입니다. 잠시 후 다시 시도해 주세요.", "The VM is #{status}. Try again in a moment.")
    end
  end

  def stage_document(file, root)
    copies = root.join('Parallex Documents')
    FileUtils.mkdir_p(copies, mode: 0700)
    raise ParallexLanguage.t('문서 복사 폴더의 경로를 확인해 주세요.', 'Check the path to the document working folder.') unless copies.realpath == copies
    name = file.basename.to_s.gsub(/[\\:*?"<>|\x00-\x1f]/, '_')
    name = "_#{name}" if name.match?(/\A(?:CON|PRN|AUX|NUL|COM[1-9¹²³]|LPT[1-9¹²³])(?:\.|$)/i)
    directory = Dir.mktmpdir('open-', copies.to_s)
    target = Pathname.new(directory).join(name)
    begin
      # Word identifies open documents by basename, including working copies
      # from different directories. Reserve a distinct name for later opens.
      output = File.open(copies, 'r') do |lock|
        lock.flock(File::LOCK_EX)
        if Dir.glob(copies.join('open-*')).any? { |parent| File.exist?(File.join(parent, name)) }
          ext = File.extname(name)
          target = Pathname.new(directory).join("#{File.basename(name, ext)}-#{SecureRandom.hex(4)}#{ext}")
        end
        File.open(target, 'wx', 0600)
      end
      begin
        IO.copy_stream(file.to_s, output)
      ensure
        output.close
      end
    rescue StandardError
      FileUtils.remove_entry_secure(directory)
      raise
    end
    target.relative_path_from(root)
  end

  def viewer_bundle
    File.join(__dir__, 'ParallexViewer.app')
  end

  def focus_view(session)
    executable = File.join(viewer_bundle, 'Contents/MacOS/ParallexViewer')
    system(executable, '--focus-session', session.to_s) ? :focused : ($?.exitstatus == 1 ? :missing : :busy)
  end

  def launch_view(session, display_name)
    system('/usr/bin/open', '-na', viewer_bundle, '--args', session.to_s, display_name)
  end

  def focus_native_view(session, relative)
    executable = File.join(viewer_bundle, 'Contents/MacOS/ParallexViewer')
    system(executable, '--focus-native-session', session.to_s, relative) ? :focused : ($?.exitstatus == 1 ? :missing : :busy)
  end

  def focus_shared_native(root, file)
    family = SaveSync::FAMILIES[file.extname.downcase]
    return false unless family && file.relative_path_from(root).each_filename.first != '..'
    views = root.join('Parallex View')
    return false unless views.directory? && views.realpath == views
    Dir.glob(views.join('*', 'native-shared.json')).any? do |marker|
      session = Pathname.new(marker).dirname
      next false unless session.basename.to_s.match?(UUID) && session.realpath == session && !session.join('closed').exist?
      relative = read_record(marker)&.fetch('path', nil)
      next false unless relative.is_a?(String) && relative.valid_encoding? && relative.bytesize <= 32_768 &&
        !relative.match?(/[\\:*?"<>|\x00-\x1f]/) && relative.split('/', -1).none? { |part| ['', '.', '..'].include?(part) }
      candidate = root.join(relative)
      next false unless candidate.file? && candidate.realpath.relative_path_from(root).each_filename.first != '..' &&
        same_document?(candidate.to_s, file)
      request = read_record(session.join('request.json'))
      next false unless request && request['family'] == family && request['session'] == session.basename.to_s &&
        ((family == 'hwp' && request['launchBlank'] == true) || request['parentSession'].to_s.match?(UUID))
      result = focus_native_view(session, relative)
      raise ParallexLanguage.t('문서 창의 응답을 기다리고 있어요. 잠시 후 다시 열어 주세요.', 'Waiting for the document window to respond. Try opening it again in a moment.') if result == :busy
      result == :focused
    rescue Errno::ENOENT
      false
    end
  end

  def start_sync
    return unless File.directory?(SaveSync.registry)
    log = File.join(SaveSync.registry, 'sync.log')
    pid = Process.spawn('/usr/bin/ruby', File.join(__dir__, 'sync.rb'), in: '/dev/null', out: '/dev/null', err: [log, 'a'], pgroup: true)
    Process.detach(pid)
  end

  def read_record(path)
    return unless File.file?(path) && !File.symlink?(path)
    value = JSON.parse(File.read(path))
    value if value.is_a?(Hash)
  rescue JSON::ParserError, Errno::ENOENT
    nil
  end

  UUID = /\A[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\z/i

  # APFS may return different Unicode spellings of the same directory entry.
  # Do not merge independent names that happen to be hard links.
  def same_document?(path, file)
    path == file.to_s || (File.identical?(path, file) &&
      File.identical?(File.dirname(path), file.dirname) &&
      File.basename(path).unicode_normalize.casecmp?(file.basename.to_s.unicode_normalize))
  end

  def previous_views(index, root, file)
    records = Dir.glob(index.join('*.json')).map do |path|
      r = read_record(path)
      r if r && r['view'].to_s.match?(UUID)
    end.compact
    # Adopt a still-open external document from an older version on its first
    # Finder reopen. Those builds used the edit UUID as their initial view UUID.
    known = records.map { |r| r['edit'] }
    Dir.glob(File.join(SaveSync.registry, '*.json')).each do |path|
      id = File.basename(path, '.json')
      next unless id.match?(UUID) && !known.include?(id)
      edit = read_record(path)
      next unless edit && same_document?(SaveSync.source_path(edit), file)
      rel = Pathname.new(edit.fetch('stage')).relative_path_from(root).to_s
      next unless rel.start_with?('Parallex Documents/open-')
      req = read_record(root.join('Parallex View', id, 'request.json'))
      next unless req && req['session'] == id && !req['editSession']
      records << { 'source' => file.to_s, 'relative' => rel, 'view' => id, 'edit' => id, 'legacy' => true }
    end
    records
  end

  def existing_document(index, root, file)
    recover = nil
    considered_recovery = false
    previous_views(index, root, file).sort_by { |r| -r.fetch('created', 0) }.each do |r|
      session = root.join('Parallex View', r.fetch('view'))
      relative = r.fetch('relative')
      edit_id = r['edit']
      edit = read_record(File.join(SaveSync.registry, "#{edit_id}.json")) if edit_id.to_s.match?(UUID)
      next if edit && edit['restoreGuard']
      original_name = File.basename(relative)
      current_name = session.join('working-name')
      current_name = current_name.file? ? File.read(current_name, encoding: 'UTF-8').chomp : r.fetch('workingName', original_name)
      moved = !current_name.unicode_normalize.casecmp?(original_name.unicode_normalize)
      if moved
        saved_as = (edit || {}).fetch('saveAs', {}).values.find do |other|
          other['name'].to_s.unicode_normalize.casecmp?(current_name.unicode_normalize)
        end
        next unless saved_as && same_document?(SaveSync.source_path(saved_as), file)
      else
        source = edit ? SaveSync.source_path(edit) : r.fetch('source')
        next unless same_document?(source, file)
      end
      unless session.join('closed').exist? || session.join('document-closed').exist?
        # LaunchServices can return before the viewer registers with the window
        # server. A second open arriving immediately must wait for the first.
        deadline = r.fetch('launched', r.fetch('created', 0)) + 5
        loop do
          result = focus_view(session)
          if result == :focused
            queue = root.join(edit_id ? 'Parallex Edit Inbox' : 'Parallex Inbox')
            failed = queue.join("#{r.fetch('view')}.failed")
            retrying = failed.sub_ext('.retrying')
            if failed.file? || retrying.file?
              File.rename(failed, retrying) if failed.file?
              begin
                post_open(root, r.fetch('view'), edit_id, relative, current_name, r['baseline'])
              rescue StandardError
                File.rename(retrying, failed) unless failed.exist?
                raise
              else
                File.unlink(retrying)
              end
            end
            return [:focused, nil]
          end
          raise ParallexLanguage.t('기존 문서 창이 응답을 기다리고 있어요. 잠시 후 다시 열어 주세요.', 'The open document window is waiting for a response. Try opening it again in a moment.') if result == :busy
          break if Time.now.to_f >= deadline
          sleep 0.15
        end
      end
      # The document can still be open in Windows if its Mac viewer crashed or
      # detached. Reuse the exact working copy if the Mac original is current.
      # When more than one historical copy exists, only the newest known view
      # may be recovered. Still check the remaining records for a live window.
      next if considered_recovery || r['legacy']
      considered_recovery = true
      destination = moved ? saved_as : edit
      if destination && !destination['conflicted'] &&
          root.join(relative).to_s == edit['stage'] && root.join(relative).file?
        baseline = Digest::SHA256.file(file).hexdigest
        recover = r.merge('workingName' => current_name, 'baseline' => baseline) if baseline == destination['base']
      end
    end
    [:open, recover]
  end

  def publish_view(root, id, edit_id, relative, title)
    views = root.join('Parallex View')
    FileUtils.mkdir_p(views, mode: 0700)
    raise ParallexLanguage.t('문서 창 폴더의 경로를 확인해 주세요.', 'Check the path to the document window folder.') unless views.realpath == views
    session = views.join(id)
    family = SaveSync::FAMILIES.fetch(File.extname(title).downcase)
    hint = edit_id || File.basename(File.dirname(relative))
    # Publish atomically. WebDAV caches missing files inside a visible directory.
    pending = Pathname.new(Dir.mktmpdir('.preparing-', views.to_s))
    begin
      Dir.mkdir(pending.join('input'), 0700)
      File.write(pending.join('heartbeat'), '')
      request = {session: id, title: title, family: family, folderHint: hint}
      request[:editSession] = edit_id if edit_id
      File.write(pending.join('request.json'), JSON.generate(request))
      File.rename(pending, session)
    ensure
      FileUtils.remove_entry_secure(pending.to_s) if pending.exist?
    end
    session
  end

  def post_open(root, id, edit_id, relative, title, baseline)
    queue = root.join(edit_id ? 'Parallex Edit Inbox' : 'Parallex Inbox')
    FileUtils.mkdir_p(queue, mode: 0700)
    raise ParallexLanguage.t('요청 폴더가 공유 폴더 밖에 있습니다.', 'The request folder is outside the shared folder.') unless queue.realpath == queue
    job = {path: relative}
    job[:editSession] = edit_id if edit_id
    job[:workingName] = title if edit_id && title != File.basename(relative)
    job[:baseline] = baseline if baseline
    atomic_write(queue.join("#{id}.json"), JSON.generate(job))
  end

  def open_document(index, root, file)
    return if focus_shared_native(root, file)
    state, previous = existing_document(index, root, file)
    return if state == :focused
    rel = file.relative_path_from(root)
    # Word treats the UTM share as an HTTP upload location and can report a
    # successful title change before the file exists. Edit shared Word files
    # on the guest's local disk and publish them to the same Mac original.
    # The default Windows WebDAV redirector cannot read a file over 50,000,000
    # bytes. Use the same local edit and save-back path for large shared files.
    working_copy = rel.each_filename.first == '..' || SaveSync::FAMILIES[file.extname.downcase] == 'word' || file.size > 50_000_000
    baseline = previous && previous['baseline']
    if previous
      edit_id = previous.fetch('edit')
      rel = Pathname.new(previous.fetch('relative'))
    elsif working_copy
      rel = stage_document(file, root)
      staged = root.join(rel)
      baseline = Digest::SHA256.file(staged).hexdigest
      edit_id = SaveSync.register(file, staged, baseline)
    end
    raise ParallexLanguage.t('Windows에서 사용할 수 없는 문서 경로입니다.', 'Windows cannot open this document path.') if rel.to_s.match?(/[\\:*?"<>|\x00-\x1f]/)
    view_id = working_copy && !previous ? edit_id : SecureRandom.uuid
    title = previous ? previous.fetch('workingName') : rel.basename.to_s
    session = publish_view(root, view_id, edit_id, rel.to_s, title)
    record = {source: previous ? previous.fetch('source') : file.to_s, workingName: title,
              relative: rel.to_s, view: view_id, edit: edit_id, baseline: baseline, created: Time.now.to_f}
    path = index.join("#{view_id}.json")
    atomic_write(path, JSON.generate(record))
    post_open(root, view_id, edit_id, rel.to_s, title, baseline)
    raise ParallexLanguage.t('맥 문서 창을 열 수 없어요.', 'Couldn’t open the document window on your Mac.') unless launch_view(session, file.basename.to_s)
    atomic_write(path, JSON.generate(record.merge(launched: Time.now.to_f)))
    if previous
      old_index = index.join("#{previous.fetch('view')}.json")
      File.unlink(old_index) if old_index.file?
    end
  end

  def enqueue(paths)
    cfg = config
    root = Pathname.new(File.realpath(cfg.fetch('share')))
    raise ParallexLanguage.t('문서 창 구성 요소를 찾을 수 없어요. Parallex 앱을 다시 빌드해 주세요.', 'The document viewer is missing. Reinstall Parallex.') unless File.directory?(viewer_bundle)
    files = paths.map do |path|
      file = Pathname.new(File.realpath(path))
      raise ParallexLanguage.t('한글, Word, Excel, PowerPoint 문서를 선택해 주세요.', 'Choose a Hangul, Word, Excel, or PowerPoint document.') unless file.file? && SaveSync::FAMILIES.key?(file.extname.downcase)
      file
    end
    index_key = Digest::SHA256.hexdigest(JSON.generate([cfg.fetch('vm'), root.to_s]))
    index = Pathname.new(File.dirname(@settings)).join('OpenDocuments', index_key)
    FileUtils.mkdir_p(index, mode: 0700)
    # Serialise Finder opens across bridge processes, including staging and launch.
    File.open(index, 'r') do |lock|
      lock.flock(File::LOCK_EX)
      with_document_vm(cfg) do
        files.uniq.each { |file| open_document(index, root, file) }
        start_sync
      end
    end
    cfg.fetch('vm')
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    bridge = Bridge.new
    case ARGV.shift
    when 'list' then puts bridge.utm('list').lines.drop(1)
    when 'connect' then bridge.connect(*ARGV)
    when 'vm-id' then puts bridge.config.fetch('vm')
    when 'status' then puts bridge.utm('status', bridge.config.fetch('vm'))
    when 'start' then puts bridge.manual_vm(start_if_stopped: true)
    when 'manual-vm' then puts bridge.manual_vm
    when 'stop'
      bridge.idle_power.manual!
      bridge.utm('stop', '--request', bridge.config.fetch('vm'))
    when 'open' then puts bridge.enqueue(ARGV)
    else abort 'Unknown command'
    end
  rescue StandardError => e
    abort e.message
  end
end
