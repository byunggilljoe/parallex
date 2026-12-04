# encoding: UTF-8
require_relative 'language'
require 'fileutils'
require 'json'
require 'open3'
require 'securerandom'

# Coordinates the last-window timer with document launches and manual VM control.
# Coordination files are local to this Mac. Each lease pins one VM/share pair.
class IdlePower
  GRACE = 60
  POLL = 5
  DRAIN_TIMEOUT = 90

  def initialize(settings = File.expand_path('~/Library/Application Support/Parallex/settings.json'))
    @settings = settings.to_s
    @dir = File.dirname(@settings)
    @state_path = File.join(@dir, 'idle-power.json')
    @home = File.join(__dir__, 'ParallexHome.app/Contents/MacOS/ParallexHome')
    @ctl = ['/Applications', File.expand_path('~/Applications')].map { |apps|
      File.join(apps, 'UTM.app/Contents/MacOS/utmctl')
    }.find { |p| File.executable?(p) }
  end

  def synchronized
    FileUtils.mkdir_p(@dir, mode: 0700)
    File.open(File.join(@dir, 'idle-power.lock'), 'a', 0600) do |lock|
      lock.flock(File::LOCK_EX)
      yield
    end
  end

  def state
    data = JSON.parse(File.read(@state_path))
    data.is_a?(Hash) ? data : { 'enabled' => false }
  rescue Errno::ENOENT
    {}
  rescue JSON::ParserError, EncodingError
    # Keep opening documents even if an old or damaged preference needs resetting.
    { 'enabled' => false }
  end

  def write(data)
    tmp = @state_path + '.' + SecureRandom.uuid
    File.open(tmp, 'wx', 0600) { |f| f.write(JSON.generate(data)) }
    File.rename(tmp, @state_path)
  ensure
    File.unlink(tmp) if tmp && File.exist?(tmp)
  end

  def target(cfg)
    vm, share = cfg.values_at('vm', 'share') if cfg.is_a?(Hash)
    return unless vm.is_a?(String) && !vm.empty? && share.is_a?(String) && share.start_with?('/')
    { 'vm' => vm, 'share' => File.realpath(share) }
  rescue SystemCallError
    nil
  end

  def configured
    target(JSON.parse(File.read(@settings)))
  rescue Errno::ENOENT, JSON::ParserError
    nil
  end

  def enabled?
    state.fetch('enabled', true)
  end

  def enable(value)
    synchronized do
      data = state
      data['enabled'] = value
      clear_lease(data)
      dest = configured
      if value && dest && vm_status(dest) == 'started'
        arm(data, dest)
      else
        write(data)
      end
    end
    value
  end

  def manual!
    return unless block_given? || File.file?(@settings)
    synchronized do
      begin
        yield if block_given?
      ensure
        data = state
        data['seen'] = configured
        clear_lease(data)
        write(data)
      end
    end
  end

  # A fresh Home installation adopts an already-running VM. Returning to Home
  # after a manual resume or an automatic pause doesn't start another timer.
  def adopt
    return unless File.file?(@settings)
    synchronized do
      data = state
      dest = configured
      return unless dest && data.fetch('enabled', true)
      if data['lease'] && data['seen'] == dest
        ensure_worker
      elsif data['seen'] != dest
        data['seen'] = dest
        clear_lease(data)
        vm_status(dest) == 'started' ? arm(data, dest) : write(data)
      end
    end
  end

  def with_document(cfg)
    return yield unless File.file?(@settings)
    synchronized do
      started = Time.now.to_f
      begin
        yield
      ensure
        data = state
        dest = configured
        arm(data, dest, started) if dest && dest == target(cfg) && data.fetch('enabled', true)
      end
    end
  end

  def clear_lease(data)
    data.delete('lease')
    data.delete('since')
    data.delete('waiting')
  end

  def arm(data, dest, since = Time.now.to_f - GRACE)
    data['since'] = since unless data['seen'] == dest && data['lease']
    data['seen'] = dest
    data['lease'] = SecureRandom.uuid
    data.delete('waiting')
    write(data)
    ensure_worker
  end

  # Transfer the flock to the child before returning to the caller. A document
  # opening as the observer exits either uses that observer or starts its successor.
  def ensure_worker
    File.open(File.join(@dir, 'idle-power-worker.lock'), 'a', 0600) do |owner|
      return unless owner.flock(File::LOCK_EX | File::LOCK_NB)
      pid = Process.spawn('/usr/bin/ruby', File.expand_path(__FILE__), 'watch', @settings,
                          3 => owner, in: File::NULL, out: File::NULL, err: File::NULL, pgroup: true)
      Process.detach(pid)
    end
  end

  def command(*args)
    return unless args.first
    output, _, status = Open3.capture3(*args)
    output.strip if status.success?
  rescue SystemCallError, IOError
    nil
  end

  def window_count(dest)
    count = command(@home, '--window-count', dest.fetch('share'))
    Integer(count) if count && count.match?(/\A\d+\z/)
  end

  def utm_active?
    command(@home, '--utm-active') != 'false'
  end

  def vm_status(dest)
    # Invoking utmctl can open the UTM application. An idle check must not
    # launch it just to discover that the virtual machine is stopped.
    running = command(@home, '--utm-running')
    return 'stopped' if running == 'false'
    command(@ctl, 'status', dest.fetch('vm')) if running == 'true'
  end

  def suspend_vm(dest)
    !command(@ctl, 'suspend', dest.fetch('vm')).nil?
  end

  # Check when a pause is due, not on every window sample. Pending revisions
  # are compared against the same edit registry the Mac save worker commits.
  def pending_work?(share, since)
    return true unless File.directory?(share)
    return true if ['Parallex Inbox', 'Parallex Edit Inbox'].any? do |name|
      dir = File.join(share, name)
      File.directory?(dir) && Dir.children(dir).any? do |f|
        f.match?(/\A[0-9a-f-]{36}\.(?:json|retrying)\z/i) &&
          !File.file?(File.join(share, 'Parallex View', f.split('.').first, 'closed'))
      end
    end
    documents = File.join(share, 'Parallex Documents') + '/'
    registry = File.join(@dir, 'Edits')
    return false unless File.directory?(registry)
    Dir.children(registry).grep(/\.json\z/).any? do |file|
      edit = JSON.parse(File.read(File.join(registry, file)))
      return true unless edit.is_a?(Hash) && edit['stage'].is_a?(String)
      stage = edit.fetch('stage')
      next false unless stage.start_with?(documents)
      dir = File.dirname(stage)
      next false unless File.directory?(dir)
      Dir.children(dir).any? do |name|
        next false unless name == 'latest.txt' || name.start_with?('upload-', 'save-as-')
        # Old retries whose payload already reached the Mac do not belong to
        # this use of the VM. The Mac sync worker can still apply them later.
        next false if File.mtime(File.join(dir, name)).to_f < since
        case name
        when /\Aupload-.*\.tmp\z/
          true
        when 'latest.txt'
          File.binread(File.join(dir, name), 65) != edit['applied']
        when /\Asave-as-([0-9a-f]{64})\.json\z/
          key = Regexp.last_match(1)
          manifest = JSON.parse(File.binread(File.join(dir, name), 8192))
          !manifest.is_a?(Hash) || !manifest['hash'].is_a?(String) ||
            manifest['hash'] != edit.dig('saveAs', key, 'applied')
        else
          false
        end
      end
    end
  rescue SystemCallError, IOError, JSON::ParserError, KeyError, TypeError
    true
  end

  def status
    case state['waiting']
    when 'guest'
      ParallexLanguage.t('자동 일시 정지를 위해 Windows의 저장 완료 응답을 기다리고 있어요. 계속되면 Windows 설치 도우미에서 문서 도우미를 갱신해 주세요.', 'Waiting for Windows to confirm that your files are saved before pausing. If this continues, update the document helpers in the Windows Setup Assistant.')
    when 'sync' then ParallexLanguage.t('맥으로 문서 저장이 끝나면 자동 일시 정지를 다시 시도해요.', 'Windows will pause after documents finish saving to your Mac.')
    when 'utm' then ParallexLanguage.t('UTM을 사용하고 있어 Windows를 실행 중으로 유지해요.', 'Keeping Windows running while you use UTM.')
    else ''
    end
  end

  def waiting(data, reason)
    return if data['waiting'] == reason
    reason ? data['waiting'] = reason : data.delete('waiting')
    write(data)
  end

  def cancel_drain
    if @ticket && File.realpath(@drain_dir) == @drain_dir
      %w[request ready].each do |ext|
        path = File.join(@drain_dir, "drain-#{@ticket}.#{ext}")
        File.unlink(path) if File.file?(path) || File.symlink?(path)
      end
    end
  rescue Errno::ENOENT, Errno::EACCES, Errno::ENOTDIR
    nil
  ensure
    @ticket = nil
  end

  # Obtain an acknowledgement for THIS idle period. EditSync can spend a long
  # time hashing or copying a guest-local file before its first WebDAV write.
  def drained?(dest, time)
    if !@ticket || time - @requested_at >= DRAIN_TIMEOUT
      cancel_drain
      @drain_dir = File.join(dest.fetch('share'), 'Parallex Power')
      FileUtils.mkdir_p(@drain_dir, mode: 0700)
      return false unless File.realpath(@drain_dir) == @drain_dir
      uuid = SecureRandom.uuid
      File.open(File.join(@drain_dir, "drain-#{uuid}.request"), 'wx', 0600) {}
      @ticket = uuid
      @requested_at = time
      return false
    end
    ready = File.join(@drain_dir, "drain-#{@ticket}.ready")
    File.realpath(@drain_dir) == @drain_dir && File.file?(ready) && !File.symlink?(ready) &&
      File.binread(ready, 64).strip == @ticket
  rescue SystemCallError, IOError
    false
  end

  def now
    Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  def reset_timer
    cancel_drain
    @empty_since = nil
  end

  def tick(data, dest)
    if @generation != data['lease']
      @generation = data['lease']
      reset_timer
      @status_due = now
    end
    time = now
    if time >= @status_due
      status = vm_status(dest)
      return :stop if %w[paused stopped stopping pausing].include?(status)
      @status_due = time + GRACE
    end
    unless window_count(dest) == 0
      reset_timer
      waiting(data, nil)
      return :waiting
    end
    @empty_since ||= time
    return :waiting if time - @empty_since < GRACE
    if utm_active?
      reset_timer
      waiting(data, 'utm')
      return :waiting
    end
    unless drained?(dest, time)
      waiting(data, 'guest')
      return :waiting
    end
    if pending_work?(dest['share'], data.fetch('since', 0))
      reset_timer
      waiting(data, 'sync')
      return :waiting
    end
    # Native child windows can launch independently of Bridge. Sample again
    # after draining, while regular document opens share our transition lock.
    if window_count(dest) == 0 && configured == dest && vm_status(dest) == 'started' && suspend_vm(dest)
      :stop
    else
      reset_timer
      :waiting
    end
  end

  def watch(owner)
    loop do
      stopped = synchronized do
        data = state
        dest = configured
        stop = !data.fetch('enabled', true) || !data['lease'] || !dest || data['seen'] != dest
        stop ||= tick(data, dest) == :stop
        if stop
          cancel_drain
          if data['lease']
            clear_lease(data)
            write(data)
          end
          owner.flock(File::LOCK_UN)
        end
        stop
      end
      break if stopped
      sleep POLL
    end
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    action = ARGV.shift
    power = action == 'watch' ? IdlePower.new(ARGV.fetch(0)) : IdlePower.new
    case action
    when 'get' then puts power.enabled?
    when 'set'
      raise ArgumentError unless %w[on off].include?(ARGV[0])
      puts power.enable(ARGV[0] == 'on')
    when 'status' then puts power.status
    when 'adopt' then power.adopt
    when 'manual' then power.manual!
    when 'watch' then power.watch(File.for_fd(3))
    else abort 'Unknown power command'
    end
  rescue StandardError => e
    abort e.message
  end
end
