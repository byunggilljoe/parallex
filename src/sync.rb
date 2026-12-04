require_relative 'language'
require 'json'
require 'digest'
require 'fileutils'
require 'tempfile'
require 'securerandom'

class SaveSync
  FAMILIES = {
    '.hwp' => 'hwp', '.hwpx' => 'hwp', '.doc' => 'word', '.docx' => 'word',
    '.xls' => 'excel', '.xlsx' => 'excel', '.ppt' => 'powerpoint', '.pptx' => 'powerpoint'
  }.freeze

  def self.registry
    File.expand_path('~/Library/Application Support/Parallex/Edits')
  end

  def self.register(original, staged, baseline = Digest::SHA256.file(staged).hexdigest)
    FileUtils.mkdir_p(registry, mode: 0700)
    entry = { 'source' => original.to_s, 'stage' => staged.to_s, 'base' => baseline }
    entry['identity'] = identity(original)
    id = SecureRandom.uuid
    write_record(File.join(registry, "#{id}.json"), entry)
    id
  end

  def self.identity(path)
    stat = File.lstat(path)
    [stat.dev, stat.ino, stat.birthtime.to_i, stat.birthtime.nsec] if stat.file?
  rescue Errno::ENOENT, Errno::ENOTDIR, Errno::EACCES
    nil
  end

  # The Darwin file-ID namespace survives a Finder rename even when another
  # file appears at the old path. Check creation time as well as the inode.
  def self.source_path(state)
    path = state['source']
    id = state['identity']
    return path unless path && id && identity(path) != id
    File.open("/.vol/#{id[0]}/#{id[1]}", File::RDONLY | File::NONBLOCK) do |file|
      return path unless file.stat.file? && file.stat.nlink == 1
      buffer = "\0".b * 1024 # Darwin MAXPATHLEN; F_GETPATH returns a NUL-terminated path.
      file.fcntl(50, buffer)
      resolved = buffer.split("\0", 2).first.force_encoding(Encoding::UTF_8)
      return path unless resolved.valid_encoding? && identity(resolved) == id
      return path unless File.realpath(resolved) == resolved
      # In-place saves by other Mac editors may move the discarded original to
      # the Trash or a temporary backup. Continue to compare the replacement.
      return path if resolved.split('/').any? { |part| %w[.Trash .Trashes .TemporaryItems].include?(part) }
      return path if File.file?(path) && File.extname(resolved).downcase != File.extname(path).downcase
      resolved
    end
  rescue SystemCallError, IOError
    path
  end

  def self.refresh_location(state)
    path = source_path(state)
    return unless path
    old = state['source']
    if old != path
      state['source'] = path
      state['status']['path'] = path if state.dig('status', 'path') == old
    end
    # An editor's atomic save replaces the inode at the same path. Its contents
    # are still checked against the synchronized hash before overwriting it.
    id = identity(path)
    state['identity'] = id if id
  end

  def self.status(state, kind, path, revision = nil, message = nil)
    result = { 'kind' => kind, 'path' => path, 'revision' => revision, 'message' => message }.compact
    return if state['status'] && state['status'].reject { |key,_| key == 'time' } == result
    state['status'] = result.merge('time' => Time.now.to_f)
  end

  def self.check_folder(path)
    folder = File.dirname(path)
    raise IOError, ParallexLanguage.t('맥 저장 폴더의 위치를 확인해 주세요.', 'Check the save folder on your Mac.') unless File.directory?(folder) && File.realpath(folder) == folder
  end

  def self.write_record(path, entry)
    Tempfile.create('record', File.dirname(path)) do |t|
      t.write(JSON.generate(entry))
      t.close
      File.rename(t.path, path)
    end
  end

  def self.guard_restore(share)
    return unless File.directory?(registry)
    # The Mac share is outside the VM snapshot. A rolled-back guest can
    # otherwise publish older documents on its first post-restore scan.
    root = File.join(File.realpath(share), 'Parallex Documents') + '/'
    Dir.glob(File.join(registry, '*.json')).each do |record|
      File.open(record + '.lock', File::RDWR | File::CREAT, 0600) do |lock|
        lock.flock(File::LOCK_EX)
        entry = JSON.parse(File.read(record))
        next unless entry.fetch('stage').start_with?(root)
        entry['restoreGuard'] = entry['conflicted'] = true
        entry.fetch('saveAs', {}).each_value do |state|
          state['restoreGuard'] = true
          state.delete('base')
          state.delete('pendingFile')
        end
        write_record(record, entry)
      end
    end
  end

  def self.apply(record)
    File.open(record + '.lock', File::RDWR | File::CREAT, 0600) do |lock|
      lock.flock(File::LOCK_EX)
      before = File.read(record)
      entry = JSON.parse(before)
      dir = File.dirname(entry.fetch('stage'))
      begin
        refresh_location(entry)
        entry.fetch('saveAs', {}).each_value { |state| refresh_location(state) }
        raise IOError, ParallexLanguage.t('공유 폴더의 작업 파일을 찾을 수 없어요.', 'The working file is missing from the shared folder.') unless File.directory?(dir) && File.realpath(dir) == dir
        files = Dir.children(dir)
        entry.delete('syncError')
        begin
          apply_original(record, entry, dir)
        rescue SystemCallError, IOError => e
          status(entry, 'error', entry['source'], nil, e.message)
        end
        files.each do |file|
          next unless file.match?(/\Asave-as-[a-f0-9]{64}\.json\z/)
          apply_saved_as(record, entry, dir, file)
        end
      rescue SystemCallError, IOError => e
        entry['syncError'] = e.message
      ensure
        write_record(record, entry) unless before == JSON.generate(entry)
      end
    end
  end

  def self.apply_original(record, entry, dir)
    marker = File.join(dir, 'latest.txt')
    return unless File.file?(marker) && !File.symlink?(marker)
    digest = File.binread(marker, 65)
    return unless digest.match?(/\A[0-9a-f]{64}\z/) && digest != entry['applied']
    payload = File.join(dir, "#{digest}.bin")
    source = entry.fetch('source')
    return status(entry, 'pending', source, digest) unless File.file?(payload) && !File.symlink?(payload)
    check_folder(source)
    Tempfile.create(['.parallex-', File.extname(source)], File.dirname(source)) do |tmp|
      # Preserve the Mac original's metadata on normal saves.
      tmp.close
      FileUtils.copy_entry(source, tmp.path, true) if File.file?(source) && !File.symlink?(source)
      File.open(tmp.path, 'wb') { |out| IO.copy_stream(payload, out); out.fsync }
      raise IOError, ParallexLanguage.t('전송한 파일의 내용을 다시 확인하고 있어요.', 'Verifying the transferred file again.') unless Digest::SHA256.file(tmp.path).hexdigest == digest
      return if source_path(entry) != source
      current = Digest::SHA256.file(source).hexdigest if File.file?(source) && !File.symlink?(source)
      conflict = nil
      if current == digest
        entry['base'] = digest
      elsif current == entry.fetch('base') && !entry['conflicted']
        File.rename(tmp.path, source)
        entry['base'] = digest
      else
        ext = File.extname(source)
        index = 0
        loop do
          number = index.zero? ? '' : " #{index}"
          suffix = " (Windows #{File.basename(record, '.json')[0,8]}-#{digest[0,10]}#{number})#{ext}"
          stem = File.basename(source, ext).byteslice(0, 255 - suffix.bytesize).scrub('')
          conflict = File.join(File.dirname(source), stem + suffix)
          begin
            File.link(tmp.path, conflict)
            break
          rescue Errno::EEXIST
            break if File.file?(conflict) && !File.symlink?(conflict) && Digest::SHA256.file(conflict).hexdigest == digest
            index += 1
          end
        end
        entry['conflicted'] = true
      end
      entry['applied'] = digest
      entry['identity'] = identity(source) if File.file?(source)
      status(entry, conflict ? 'conflict' : 'saved', conflict || source, digest)
    end
  end

  def self.apply_saved_as(record, entry, dir, file)
    manifest = File.join(dir, file)
    return unless File.file?(manifest) && !File.symlink?(manifest)
    begin
      version = JSON.parse(File.binread(manifest, 8192))
    rescue JSON::ParserError, EncodingError
      return # A WebDAV write may still be in progress.
    end
    return unless version.is_a?(Hash)
    name, digest = version.values_at('name', 'hash')
    return unless name.is_a?(String) && name.valid_encoding? && name.length <= 255
    return if name.match?(/\A[.~]|[\\\/:*?"<>|\x00-\x1f]/) || !FAMILIES.key?(File.extname(name).downcase)
    key = Digest::SHA256.hexdigest(name)
    return unless file == "save-as-#{key}.json" && digest.is_a?(String) && digest.match?(/\A[0-9a-f]{64}\z/)
    outputs = entry['saveAs'] ||= {}
    state = outputs[key] ||= { 'name' => name }
    return if state['applied'] == digest
    target = state['source']
    intended = target || File.join(File.dirname(entry.fetch('source')), name)
    payload = File.join(dir, "#{digest}.bin")
    return status(state, 'pending', intended, digest) unless File.file?(payload) && !File.symlink?(payload)
    check_folder(intended)
    folder = File.dirname(intended)
    Tempfile.create('.parallex-', folder) do |tmp|
      tmp.close
      stat = File.lstat(target) if target && (File.exist?(target) || File.symlink?(target))
      FileUtils.copy_entry(target, tmp.path, true) if stat && stat.file?
      File.open(tmp.path, 'wb') { |out| IO.copy_stream(payload, out); out.fsync }
      raise IOError, ParallexLanguage.t('전송한 파일의 내용을 다시 확인하고 있어요.', 'Verifying the transferred file again.') unless Digest::SHA256.file(tmp.path).hexdigest == digest
      return if target && source_path(state) != target
      current = Digest::SHA256.file(target).hexdigest if stat && stat.file?
      # The guest may publish a newer revision while recovering a previous first install.
      if stat && state['pendingFile'] == [stat.dev, stat.ino, current]
        state['base'] = current
      end
      unless current == digest && (state['base'] || state['restoreGuard'])
        if state['base'] && current == state['base'] && !state['restoreGuard']
          File.rename(tmp.path, target)
        else
          install_new_output(record, entry, state, tmp.path, folder, digest)
        end
      end
      state.delete('pendingFile')
      state['applied'] = state['base'] = digest
      state['identity'] = identity(state.fetch('source'))
      status(state, state['collision'] ? 'conflict' : 'saved', state.fetch('source'), digest)
    end
  rescue SystemCallError, IOError => e
    raise unless state
    status(state, 'error', intended, digest, e.message)
  end

  def self.install_new_output(record, entry, state, temp, folder, digest)
    name = state.fetch('name')
    ext = File.extname(name)
    label = File.basename(record, '.json')[0, 8]
    stat = File.stat(temp)
    # Start with a conflict name if the previously synchronized file was moved or edited.
    index = state['base'] ? 1 : 0
    previous = state['source'] || File.join(folder, name)
    loop do
      suffix = case index
               when 0 then ext
               when 1 then " (Windows #{label})#{ext}"
               else " (Windows #{label} #{index})#{ext}"
               end
      stem = File.basename(name, ext).byteslice(0, 255 - suffix.bytesize).scrub('')
      target = File.join(folder, stem + suffix)
      index += 1
      next if File.exist?(target) || File.symlink?(target)
      state['source'] = target
      if index > 1
        state['collision'] = true
        state['otherPath'] = previous if File.exist?(previous) || File.symlink?(previous)
      end
      state.delete('identity')
      state.delete('base')
      state['pendingFile'] = [stat.dev, stat.ino, digest]
      write_record(record, entry)
      begin
        File.link(temp, target) # Never replace a file that arrived while preparing this version.
        state.delete('restoreGuard') # This destination was created after restore.
        return
      rescue Errno::EEXIST
        next
      end
    end
  end

  def self.run
    loaded = Digest::SHA256.file(__FILE__).hexdigest
    File.open(File.join(registry, 'worker.lock'), 'a', 0600) do |lock|
      return unless lock.flock(File::LOCK_EX | File::LOCK_NB)
      loop do
        Dir.glob(File.join(registry, '*.json')).each do |record|
          begin
            apply(record)
          rescue SystemCallError, JSON::ParserError, IOError => e
            warn "#{Time.now}: #{e.message}"
          end
        end
        sleep 2
        # The application bundle may be replaced while this background worker is alive.
        # Finish the current records and release the singleton lock before changing code.
        begin
          break if Digest::SHA256.file(__FILE__).hexdigest != loaded &&
                   system('/usr/bin/ruby', '-c', __FILE__, out: File::NULL, err: File::NULL)
        rescue Errno::ENOENT
          next
        end
      end
    end
    exec('/usr/bin/ruby', __FILE__)
  end
end

SaveSync.run if $PROGRAM_NAME == __FILE__
