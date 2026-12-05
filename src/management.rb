# encoding: UTF-8
require_relative 'bridge'
require 'base64'
require 'uri'

class Management < Bridge
  LARGE_FILE_PREFERENCE = 'Parallex-LargeFiles.txt'
  WEBCLIENT_SCRIPT = 'Parallex-Set-WebDAV-Limit.cmd'

  def welcome_state
    if File.file?(@settings)
      begin
        saved = config
        return 'configured' if saved.is_a?(Hash) && %w[vm share].all? { |key| saved[key].is_a?(String) && !saved[key].empty? }
      rescue JSON::ParserError
        # A partially written or invalid connection can be set up again from the guide.
      end
    end
    File.file?(welcome_marker) ? 'seen' : 'new'
  end

  def dismiss_welcome
    return unless welcome_state == 'new'
    FileUtils.mkdir_p(File.dirname(@settings), mode: 0700)
    atomic_write(welcome_marker, "1\n")
  end

  private def welcome_marker
    File.join(File.dirname(@settings), 'welcome-dismissed')
  end

  def windows_resources
    bundled = File.join(__dir__, 'windows')
    File.directory?(bundled) ? bundled : File.expand_path('../windows', __dir__)
  end

  def guest(script)
    vm = config.fetch('vm')
    prefix = "[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false); $ProgressPreference='SilentlyContinue'; $ErrorActionPreference='Stop';\n"
    wrapped = prefix + "try {\n" + script + "\n} catch { [Console]::Error.WriteLine($_.Exception.Message); exit 1 }"
    encoded = Base64.strict_encode64(wrapped.encode('UTF-16LE'))
    utm('exec', vm, '--cmd', 'powershell.exe', '-NoProfile', '-NonInteractive', '-EncodedCommand', encoded)
  end

  def large_file_limit
    value = guest(<<~'PS')
      $service = Get-Service WebClient -ErrorAction SilentlyContinue
      if (!$service) { 'service-missing'; return }
      $key = Get-Item -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\WebClient\Parameters'
      $limit = $key.GetValue('FileSizeLimitInBytes')
      if ($null -eq $limit) { '50000000' }
      elseif ($key.GetValueKind('FileSizeLimitInBytes') -eq 'DWord') { [long]$limit -band 4294967295L }
      else { 'invalid-type' }
    PS
    case value
    when 'service-missing'
      raise ParallexLanguage.t('Windows에서 WebClient 서비스를 찾을 수 없어요.', 'The Windows WebClient service could not be found.')
    when 'invalid-type'
      raise ParallexLanguage.t('FileSizeLimitInBytes 값의 형식을 DWORD로 확인해 주세요.', 'In the Windows registry, check that FileSizeLimitInBytes is a DWORD value.')
    end
    Integer(value, 10)
  end

  def large_file_mode(choice = nil)
    path = File.join(File.realpath(config.fetch('share')), LARGE_FILE_PREFERENCE)
    if choice.nil?
      return 'stream' unless File.file?(path) && !File.symlink?(path)
      return File.binread(path, 16).chomp == 'windows' ? 'windows' : 'stream'
    end
    raise ParallexLanguage.t('지원하지 않는 대용량 파일 전송 방식이에요.', 'This large file transfer method is unavailable.') unless %w[stream windows].include?(choice)
    if choice == 'windows' && large_file_limit <= 50_000_000
      raise ParallexLanguage.t('Windows 공유 파일 한도가 아직 50 MB 이하예요. 설정 스크립트를 관리자 권한으로 실행하고 Windows를 재시작한 뒤 다시 선택해 주세요.', 'The Windows shared drive limit is still 50 MB or less. Run the setup script as administrator, restart Windows, then try again.')
    end
    atomic_write(path, choice + "\n")
    choice
  end

  def export_large_file_script
    root = File.realpath(config.fetch('share'))
    path = File.join(root, WEBCLIENT_SCRIPT)
    bytes = File.binread(File.join(windows_resources, WEBCLIENT_SCRIPT))
    Tempfile.create(['.parallex-limit-', '.tmp'], root) do |tmp|
      tmp.binmode
      tmp.write(bytes)
      tmp.close
      begin
        File.link(tmp.path, path)
      rescue Errno::EEXIST
        same_script = !File.symlink?(path) && File.file?(path) && File.size(path) == bytes.bytesize && File.binread(path) == bytes
        raise ParallexLanguage.t('공유 폴더에 같은 이름의 다른 항목이 있어요. %s의 이름을 바꾼 뒤 다시 시도해 주세요.', 'An item named %s already exists in the shared folder. Rename it and try again.', WEBCLIENT_SCRIPT) unless same_script
      end
    end
    path
  end

  def snapshot_rows
    rows = JSON.parse(utm('snapshot', 'list', config.fetch('vm'), '--json'))
    raise ParallexLanguage.t('복구 지점 목록을 읽을 수 없어요.', 'Couldn’t read the list of VM snapshots.') unless rows.is_a?(Array)
    rows
  end

  def snapshot_list
    snapshot_rows.map { |row| "#{row.fetch('id')}  #{row.fetch('name').to_s.gsub(/[\r\n]/, ' ')}" }.join("\n")
  end

  def restore(id)
    raise ParallexLanguage.t('선택한 복구 지점이 사라졌어요.', 'The selected snapshot is no longer available.') unless snapshot_rows.any? { |row| row.fetch('id') == id }
    SaveSync.guard_restore(config.fetch('share'))
    utm('snapshot', 'restore', config.fetch('vm'), '--snapshot', id)
  end

  def diagnostics
    cfg = config
    state = utm('status', cfg.fetch('vm'))
    report = [ParallexLanguage.t('VM 상태', 'VM status') + "  #{state}",
              ParallexLanguage.t('맥 공유 폴더', 'Mac shared folder') + "  #{cfg.fetch('share')}"]
    return report.join("\n") unless state == 'started'
    begin
      guest_status = guest(<<~'PS')
        $user=(Get-CimInstance Win32_ComputerSystem).UserName
        $helpers=[ordered]@{}
        if ($user) {
          $workers=@(Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object {$_.SessionId -ne 0})
          foreach ($helper in 'Parallex','EditSync','WindowView') {
            $helpers[$helper]=[bool]($workers | Where-Object {$_.CommandLine -match ('-File\s+"?[^"]*\\Parallex\\'+$helper+'\.ps1(?:"|\s|$)')})
          }
        }
        @{user=$user; helpers=$helpers} | ConvertTo-Json -Compress
      PS
      guest_state = JSON.parse(guest_status)
      if guest_state['user'].to_s.empty?
        report << ParallexLanguage.t('Windows 로그인 대기 중', 'Waiting for Windows sign-in')
      else
        report << ParallexLanguage.t('Windows 로그인', 'Signed in to Windows') + "  #{guest_state['user']}"
        guest_state.fetch('helpers').each do |name, running|
          label = running ? ParallexLanguage.t('실행 중', 'running') : ParallexLanguage.t('설치 또는 실행 필요', 'install or start this helper')
          report << "#{name}  #{label}"
        end
      end
    rescue StandardError => e
      report << ParallexLanguage.t('Windows 게스트 도구와 로그인 상태를 확인해 주세요. %s', 'Check the Windows guest tools and make sure you are signed in. %s', e.message)
    end
    report.join("\n")
  end

  def install_helpers
    root = File.realpath(config.fetch('share'))
    names = %w[Parallex.ps1 EditSync.ps1 WindowView.ps1 WindowView.cs]
    source = windows_resources
    id = SecureRandom.uuid
    stage = File.join(root, "Parallex-Setup-#{id}")
    Dir.mkdir(stage, 0700)
    begin
      # Windows WebDAV can cache the previous contents (and missing paths).
      # Start the guest installer only after publishing an entire fresh set.
      hashes = names.each_with_object({}) do |name, result|
        bytes = File.binread(File.join(source, name))
        atomic_write(File.join(stage, name), bytes)
        result[name] = Digest::SHA256.hexdigest(bytes)
      end
      plan = Base64.strict_encode64(JSON.generate(id: id, hashes: hashes))
      result = guest(File.read(File.join(source, 'UserTask.ps1')) + "\n$installPlan='#{plan}'\n" +
                     File.read(File.join(source, 'SetupHelpers.ps1')))
      names.each { |name| atomic_write(File.join(root, name), File.binread(File.join(stage, name))) }
      result
    ensure
      FileUtils.remove_entry_secure(stage)
    end
  end

  private def wait_for_autologon_guest(vm, timeout: 45, retry_delay: 1)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout
    loop do
      remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
      break if remaining <= 0
      # UTM can report a running VM before its Windows guest agent accepts exec.
      # Probe with a disposable command so retries cannot open another UAC prompt.
      pid = Process.spawn(@ctl, 'exec', vm, '--cmd', 'cmd.exe', '/d', '/c', 'exit', '0',
                          in: File::NULL, out: File::NULL, err: File::NULL)
      probe = Process.detach(pid)
      if probe.join([remaining, 6].min)
        return if probe.value.success?
      else
        begin
          Process.kill('KILL', pid)
        rescue Errno::ESRCH
          # The local utmctl probe exited as its deadline expired.
        end
        probe.join
      end
      remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
      break if remaining <= 0
      sleep([remaining, retry_delay].min)
    end
    raise ParallexLanguage.t('Windows 게스트 에이전트가 응답하지 않아요. UTM에서 Windows가 부팅될 때까지 기다리고 Windows 게스트 도구가 설치되어 있는지 확인한 뒤 다시 시도하세요.', 'The Windows guest agent did not respond. Wait for Windows to finish starting in UTM, check that Windows Guest Tools are installed, then try again.')
  end

  def open_autologon
    wait_for_autologon_guest(config.fetch('vm'))
    script = %w[UserTask.ps1 OpenAutologon.ps1].map { |name| File.read(File.join(windows_resources, name)) }.join("\n")
    case guest(script)
    when 'opened' then 'opened'
    when 'sign-in-required'
      raise ParallexLanguage.t('UTM에서 Windows에 로그인한 뒤 자동 로그인 설정을 다시 여세요.', 'Sign in to Windows in UTM, then open Automatic sign-in again.')
    when 'download-unavailable'
      raise ParallexLanguage.t('Windows에서 Microsoft Autologon을 다운로드할 수 없어요. VM의 인터넷 연결을 확인한 뒤 다시 시도하세요.', 'Windows could not download Microsoft Autologon. Check the VM’s internet connection and try again.')
    when 'verification-failed'
      raise ParallexLanguage.t('Windows에서 Microsoft Autologon 다운로드를 검증할 수 없어요. VM의 날짜, 신뢰할 수 있는 인증서, 인터넷 연결을 확인하세요.', 'Windows could not verify the Microsoft Autologon download. Check the VM’s date, trusted certificates, and internet connection.')
    when 'elevation-cancelled'
      raise ParallexLanguage.t('Windows에서 관리자 승인이 취소됐어요. 계속하려면 자동 로그인 설정을 다시 여세요.', 'Administrator approval was cancelled in Windows. Open Automatic sign-in again to continue.')
    else
      raise ParallexLanguage.t('Windows에서 Autologon을 열 수 없어요. UTM 창을 확인하고, 승인이 필요하면 Windows 관리자에게 문의하세요.', 'Windows could not open Autologon. Check the UTM window and ask your Windows administrator if approval is required.')
    end
  end

  def autologon_status
    unless utm('status', config.fetch('vm')) == 'started'
      return ParallexLanguage.t('Windows가 실행 중일 때 자동 로그인 설정을 확인할 수 있어요.', 'Start or resume Windows to check its automatic sign-in setting.')
    end
    value = guest(<<~'PS')
      $key=Get-Item -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
      if ([string]$key.GetValue('AutoAdminLogon', '0') -eq '1') { 'on' } else { 'off' }
    PS
    case value
    when 'on'
      ParallexLanguage.t('Windows에서 자동 로그인이 켜져 있어요. 다음 부팅 때 설정한 계정으로 로그인을 시도해요. 일시 정지를 재개하면 기존 잠금 상태가 유지돼요.', 'Automatic sign-in is enabled in Windows. At the next startup, Windows will try the configured account. Resuming a paused VM restores its previous lock state.')
    when 'off'
      ParallexLanguage.t('Windows에서 자동 로그인이 꺼져 있어요. Windows에서 Autologon을 열고 계정 암호를 입력한 뒤 Enable을 누르세요.', 'Automatic sign-in is off in Windows. Open Autologon in Windows, enter the account password and choose Enable.')
    else
      raise ParallexLanguage.t('Windows 자동 로그인 설정을 읽을 수 없어요.', 'Could not read the Windows automatic sign-in setting.')
    end
  end

  def blank
    cfg = config
    with_document_vm(cfg) do
      root=Pathname.new(File.realpath(cfg.fetch('share')))
      views=root.join('Parallex View')
      FileUtils.mkdir_p(views, mode: 0700)
      raise ParallexLanguage.t('문서 창 폴더의 경로를 확인해 주세요.', 'Check the path to the document window folder.') unless views.realpath == views
      id=SecureRandom.uuid
      session=views.join(id)
      Dir.mktmpdir('.launch-',views.to_s).tap do |temp|
        begin
          FileUtils.mkdir(File.join(temp,'input'))
          File.write(File.join(temp,'heartbeat'),'')
          File.write(File.join(temp,'request.json'), JSON.generate(session:id, family:'hwp', title:'한글 새 문서', launchBlank:true))
          File.rename(temp,session)
        ensure
          FileUtils.remove_entry_secure(temp) if File.directory?(temp)
        end
      end
      display_title = ParallexLanguage.t('한글 새 문서', 'New Hangul Document')
      raise ParallexLanguage.t('한글 창을 열 수 없어요.', 'Couldn’t open the Hangul window.') unless launch_view(session, display_title)
    end
  end

  def office_draft(family)
    korean, english, ext = {'word'=>['문서','Document','docx'], 'excel'=>['통합 문서','Workbook','xlsx'],
                            'powerpoint'=>['프레젠테이션','Presentation','pptx']}.fetch(family)
    label = ParallexLanguage.t(korean, english)
    directory = File.expand_path('~/Documents/Parallex')
    FileUtils.mkdir_p(directory)
    templates = File.join(__dir__, 'resources')
    templates = File.expand_path('../resources', __dir__) unless File.directory?(templates)
    file = File.join(directory, "#{label} #{Time.now.strftime('%Y-%m-%d %H%M%S')}-#{SecureRandom.hex(2)}.#{ext}")
    File.open(file, 'wx', 0600) { |out| IO.copy_stream(File.join(templates, "blank.#{ext}"), out) }
    enqueue([file])
  end

  def install_launchers
    source = File.join(__dir__, 'Launchers')
    destination = File.expand_path('~/Applications')
    FileUtils.mkdir_p(destination)
    Dir.glob(File.join(source, '*.app')).sort.each do |bundle|
      target = File.join(destination, File.basename(bundle))
      if File.exist?(target)
        actual, _, ok = Open3.capture3('/usr/libexec/PlistBuddy', '-c', 'Print CFBundleIdentifier', File.join(target,'Contents/Info.plist'))
        expected, = Open3.capture2('/usr/libexec/PlistBuddy', '-c', 'Print CFBundleIdentifier', File.join(bundle,'Contents/Info.plist'))
        raise ParallexLanguage.t('같은 이름의 다른 앱이 있어요. %s', 'Another application already exists at %s.', target) unless ok.success? && actual.strip == expected.strip && !File.symlink?(target)
      end
      _, error, ok = Open3.capture3('/usr/bin/ditto', bundle, target)
      raise error unless ok.success?
      lsregister = '/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister'
      system(lsregister,'-f',target)
    end
    destination
  end

  def printer_queues
    out, err, status = Open3.capture3({'LC_ALL'=>'C'}, '/usr/bin/lpstat', '-v')
    return {} if !status.success? && (err + out).match?(/no destinations|no printers/i)
    raise err unless status.success?
    out.each_line.each_with_object({}) do |line, result|
      match = /\Adevice for ([^:\s]+): (\S+)/.match(line)
      result[match[1]] = match[2] if match
    end
  end

  def default_printer
    line, = Open3.capture2({'LC_ALL'=>'C'}, '/usr/bin/lpstat', '-d')
    line[/system default destination:\s*(\S+)/,1]
  end

  def printer_uri(name, address)
    uri = URI.parse(address)
    return address if %w[ipp ipps].include?(uri.scheme) && uri.host && !%w[localhost 127.0.0.1 ::1].include?(uri.hostname) && !uri.userinfo
    # USB and Bonjour queues can be used through the Mac's explicitly shared CUPS queue.
    listing, = Open3.capture2('/sbin/ifconfig','-a')
    bridge = listing.split(/^(?=\S)/).find do |section|
      members=section.scan(/^\s*member:\s+(\S+)/).flatten
      section.start_with?('bridge') && !members.empty? && members.all? { |member| member.start_with?('vmenet') }
    end
    ip = bridge && bridge[/^\s*inet (\d+\.\d+\.\d+\.\d+) /,1]
    raise ParallexLanguage.t('VM을 UTM 공유 네트워크에 연결하고 맥 시스템 설정에서 프린터 공유를 켜 주세요.', 'Connect the VM to UTM’s shared network and turn on Printer Sharing in Mac System Settings.') unless ip
    "ipp://#{ip}:631/printers/#{URI::DEFAULT_PARSER.escape(name, /[^A-Za-z0-9_.-]/)}"
  end

  def sync_default_printer
    name = default_printer
    raise ParallexLanguage.t('맥 시스템 설정에서 기본 프린터를 먼저 선택해 주세요.', 'Choose a default printer in Mac System Settings first.') unless name
    connect_printer(name, set_default: true)
  end

  def connect_printer(name, set_default: false)
    address = printer_queues.fetch(name) { raise ParallexLanguage.t('맥에서 선택한 프린터를 찾을 수 없어요.', 'The selected Mac printer could not be found.') }
    uri = printer_uri(name, address)
    install = %w[UserTask.ps1 ConnectPrinter.ps1].map { |n| File.read(File.join(windows_resources,n)) }.join("\n")
    data=Base64.strict_encode64(JSON.generate(name:"Parallex - #{name}",uri:uri,default:set_default))
    guest("$printer=([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('#{data}')) | ConvertFrom-Json)\n"+install)
  end
end

if $PROGRAM_NAME == __FILE__
  begin
    manager = Management.new
    command = ARGV.shift
    if %w[setup connect-printer printer-default large-file-limit].include?(command) ||
       (command == 'large-file-mode' && ARGV.first == 'windows')
      manager.manual_vm
    elsif command == 'autologon'
      manager.manual_vm(start_if_stopped: true)
    elsif %w[snapshot-create snapshot-restore].include?(command)
      manager.idle_power.manual!
    end
    case command
    when 'welcome-state' then puts manager.welcome_state
    when 'welcome-dismiss' then manager.dismiss_welcome
    when 'large-file-mode' then puts manager.large_file_mode(ARGV.shift)
    when 'large-file-limit' then puts manager.large_file_limit
    when 'large-file-script' then puts manager.export_large_file_script
    when 'diagnostics' then puts manager.diagnostics
    when 'setup' then puts manager.install_helpers
    when 'autologon' then puts manager.open_autologon
    when 'autologon-status' then puts manager.autologon_status
    when 'blank' then manager.blank
    when 'office-draft' then manager.office_draft(ARGV.fetch(0))
    when 'install-launchers' then puts manager.install_launchers
    when 'snapshot-list' then puts manager.snapshot_list
    when 'snapshot-create' then puts manager.utm('snapshot','create',manager.config.fetch('vm'),'--name',ARGV.fetch(0))
    when 'snapshot-restore' then puts manager.restore(ARGV.fetch(0))
    when 'printers' then puts manager.printer_queues.keys
    when 'connect-printer' then puts manager.connect_printer(ARGV.fetch(0))
    when 'printer-default' then puts manager.sync_default_printer
    else raise ParallexLanguage.t('지원하지 않는 메뉴입니다.', 'This menu command is unavailable.')
    end
  rescue StandardError => e
    warn e.message
    exit 1
  end
end
