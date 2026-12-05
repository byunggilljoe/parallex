use framework "Foundation"
use scripting additions

property panelResources : missing value
property interfaceLanguage : "en"
property interfaceCatalog : missing value

on refreshLanguage()
	set my interfaceCatalog to missing value
	set my interfaceLanguage to my resourceCommand("language.rb", {})
	if my interfaceLanguage is in {"ko", "en"} then return
	set catalogPath to my resourcePath("locales") & "/" & my interfaceLanguage & "/helpers.json"
	set catalogData to current application's NSData's dataWithContentsOfFile:catalogPath
	if catalogData is not missing value then set my interfaceCatalog to current application's NSJSONSerialization's JSONObjectWithData:catalogData options:0 |error|:(missing value)
end refreshLanguage

on ui(korean, english)
	if my interfaceLanguage is "ko" then return korean
	if my interfaceCatalog is not missing value then
		set translation to my interfaceCatalog's objectForKey:english
		if translation is not missing value then return translation as text
	end if
	return english
end ui

on uiValue(korean, english, replacement)
	set pattern to current application's NSString's stringWithString:(my ui(korean, english))
	return (pattern's stringByReplacingOccurrencesOfString:"%@" withString:(replacement as text)) as text
end uiValue

on resourcePath(fileName)
	if my panelResources is not missing value then return (my panelResources) & "/" & fileName
	return ((current application's NSBundle's mainBundle()'s resourcePath()) as text) & "/" & fileName
end resourcePath

on resourceCommand(fileName, args)
	set cmd to "/usr/bin/env LANG=en_US.UTF-8 /usr/bin/ruby " & quoted form of my resourcePath(fileName)
	repeat with arg in args
		set cmd to cmd & " " & quoted form of (contents of arg as text)
	end repeat
	return do shell script cmd
end resourceCommand

on bridge(args)
	return my resourceCommand("bridge.rb", args)
end bridge

on manage(args)
	return my resourceCommand("management.rb", args)
end manage

on run
	my showControlPanel()
end run

on showControlPanel()
	do shell script "/usr/bin/open " & quoted form of my resourcePath("ParallexControl.app")
end showControlPanel

on showWelcomeGuide()
	do shell script "/usr/bin/open " & quoted form of my resourcePath("ParallexGuide.app")
end showWelcomeGuide

on performHomeAction(action)
	my refreshLanguage()
	try
		considering case
			if action is "new-hwp" then
				my manage({"blank"})
			else if action is in {"new-word", "new-excel", "new-powerpoint"} then
				my manage({"office-draft", text 5 thru -1 of action})
			else if action is "guide" then
				my showWelcomeGuide()
			else if action is "start-windows" then
				my bridge({"start"})
			else if action is "show-windows" then
				my showWindowsWindow(false)
			else if action is "auto-logon" then
				my showWindowsWindow(true)
				with timeout of 240 seconds
					my manage({"autologon"})
				end timeout
			else if action is "auto-logon-status" then
				set stateMessage to my manage({"autologon-status"})
				display dialog stateMessage with title (my ui("Windows 상태", "Windows status")) buttons {(my ui("확인", "OK"))} default button 1
			else if action is "vm-status" then
				set stateMessage to my windowsStatusMessage(my bridge({"status"}))
				set powerMessage to my resourceCommand("power.rb", {"status"})
				if powerMessage is not "" then set stateMessage to stateMessage & return & return & powerMessage
				display dialog stateMessage with title (my ui("Windows 상태", "Windows status")) buttons {(my ui("확인", "OK"))} default button 1
			else if action is "shutdown-windows" then
				display dialog (my ui("열어 둔 Windows 문서를 저장한 뒤 종료해 주세요.", "Save your open Windows documents before requesting shutdown.")) ¬
					with title (my ui("Windows를 종료할까요?", "Shut down Windows?")) ¬
					buttons {(my ui("취소", "Cancel")), (my ui("종료 요청", "Shut down"))} default button 1 cancel button 1
				my bridge({"stop"})
			else if action is "snapshots" then
				my snapshotMenu()
			else if action is "setup" then
				my setupMenu()
			else if action is "connect-vm" then
				my connectWindowsVM()
			else if action is "large-files" then
				my largeFileMenu()
			else if action is "printer" then
				my connectPrinter()
			else if action is "default-printer" then
				set newPrinter to my manage({"printer-default"})
				display dialog (my uiValue("Windows 기본 프린터를 %@로 설정했어요.", "Windows default printer set to %@.", newPrinter)) buttons {(my ui("확인", "OK"))}
			else if action is "install-helpers" then
				my manage({"install-launchers"})
				display dialog (my ui("맥 응용 프로그램에 한글, Word, Excel, PowerPoint의 Windows 실행기를 추가했어요. Spotlight에서 이름을 검색하거나 Dock에 보관하세요.", ¬
						"Windows launchers for Hangul, Word, Excel, and PowerPoint were added to your Applications folder. Find them in Spotlight or keep them in your Dock.")) ¬
					buttons {(my ui("확인", "OK"))}
			else if action is "helper-files" then
				do shell script "/usr/bin/open " & quoted form of my resourcePath("windows")
			else if action is "install-guide" then
				set guideFile to "README.md"
				if my interfaceLanguage is not "en" then set guideFile to "README." & my interfaceLanguage & ".md"
				do shell script "/usr/bin/open -a TextEdit " & quoted form of my resourcePath(guideFile)
			else
				return "failed"
			end if
		end considering
		return "done"
	on error msg number n
		if n is -128 then return "cancelled"
		display alert (my ui("작업을 완료할 수 없어요", "Couldn’t complete the action")) message msg buttons {(my ui("확인", "OK"))} default button 1
		return "failed"
	end try
end performHomeAction

on windowsStatusMessage(vmState)
	if vmState is "started" then return (my ui("Windows가 실행 중이에요.", "Windows is running."))
	if vmState is "starting" then return (my ui("Windows를 시작하고 있어요.", "Windows is starting."))
	if vmState is "stopped" then return (my ui("Windows가 꺼져 있어요.", "Windows is shut down."))
	if vmState is "stopping" then return (my ui("Windows를 종료하고 있어요.", "Windows is shutting down."))
	if vmState is "paused" then return (my ui("Windows가 일시 정지되어 있어요.", "Windows is paused."))
	if vmState is "pausing" then return (my ui("Windows를 일시 정지하고 있어요.", "Windows is pausing."))
	if vmState is "resuming" then return (my ui("일시 정지했던 Windows를 다시 실행하고 있어요.", "Windows is resuming."))
	if vmState is "" then return (my ui("UTM에서 상태 정보를 보내지 않았어요. 잠시 후 다시 확인해 주세요.", "UTM has not reported a status yet. Check again in a moment."))
	return my uiValue("UTM에서 알려 준 Windows 상태는 ‘%@’입니다.", "UTM reports that Windows is “%@”.", vmState)
end windowsStatusMessage

on connectPrinter()
	set printers to my manage({"printers"})
	if printers is "" then
		display dialog (my ui("맥에 등록된 프린터가 없어요. 시스템 설정의 프린터 및 스캐너에서 사용할 프린터를 추가해 주세요.", ¬
				"Your Mac has no printers set up. Add a printer in System Settings → Printers & Scanners.")) ¬
			buttons {(my ui("확인", "OK"))}
		return
	end if
	set picked to choose from list (paragraphs of printers) ¬
		with title (my ui("Windows에 연결할 맥 프린터", "Choose a Mac printer to connect to Windows")) ¬
		with prompt (my ui("USB·Bonjour 프린터는 맥의 프린터 공유를 켜 주세요. 기본 프린터는 앱 메뉴에서 별도로 지정할 수 있어요.", ¬
			"For a USB or Bonjour printer, turn on Printer Sharing on your Mac. You can set the default printer separately in Parallex.")) ¬
		OK button name (my ui("선택", "Choose")) cancel button name (my ui("취소", "Cancel"))
	if picked is false then error number -128
	my manage({"connect-printer", item 1 of picked})
	display dialog (my ui("Windows 인쇄 창에서 연결한 Parallex 프린터를 선택할 수 있어요.", ¬
			"You can now select the connected Parallex printer in the Windows print dialog.")) ¬
		buttons {(my ui("확인", "OK"))}
end connectPrinter

on connectWindowsVM()
	set rows to my bridge({"list"})
	if rows is "" then error (my ui("UTM에 연결할 Windows 가상 머신이 없어요. 처음 사용자 안내에서 Windows VM을 만들어 주세요.", ¬
			"No Windows virtual machines were found in UTM. Open Getting Started to create one."))
	set vm to choose from list (paragraphs of rows) ¬
		with prompt (my ui("Windows 가상 머신 선택", "Choose your Windows virtual machine")) ¬
		OK button name (my ui("선택", "Choose")) cancel button name (my ui("취소", "Cancel"))
	if vm is false then error number -128
	set folderPath to POSIX path of (choose folder with prompt (my ui("UTM에 읽기·쓰기로 공유한 맥 폴더 선택", "Choose the Mac folder shared with UTM with read and write access")))
	my bridge({"connect", text 1 thru 36 of (item 1 of vm), folderPath})
	display dialog (my ui("VM과 공유 폴더를 연결했어요. Windows에 로그인한 뒤 문서 도우미를 설치하세요.", ¬
			"Your VM and shared folder are connected. Sign in to Windows, then install the document helpers.")) ¬
		buttons {(my ui("확인", "OK"))}
end connectWindowsVM

on showWindowsWindow(startIfNeeded)
	if startIfNeeded then
		set vmID to my bridge({"start"})
	else
		set vmID to my bridge({"manual-vm"})
	end if
	do shell script "/usr/bin/open -a UTM"
	my performUTMAction("show", vmID)
end showWindowsWindow

on performUTMAction(actionName, vmID)
	set actionScript to my resourcePath("utm-action.applescript")
	return do shell script "/usr/bin/osascript " & quoted form of actionScript & " " & quoted form of actionName & " " & quoted form of vmID
end performUTMAction

on chooseOfficeDocuments()
	return my dispatchDocs(choose file with prompt (my ui("Windows에서 열 한글, Word, Excel 또는 PowerPoint 문서 선택", ¬
			"Choose Hangul, Word, Excel, or PowerPoint documents to open in Windows")) with multiple selections allowed)
end chooseOfficeDocuments

on open incomingFiles
	my dispatchDocs(incomingFiles)
end open

on dispatchDocs(incomingFiles)
	try
		set args to {"open"}
		repeat with doc in incomingFiles
			set end of args to POSIX path of doc
		end repeat
		set vmID to my bridge(args)
		try
			my performUTMAction("minimize", vmID)
		end try
		return true
	on error msg number n
		if n is -128 then return false
		my refreshLanguage()
		set welcomeState to ""
		try
			set welcomeState to my manage({"welcome-state"})
		end try
		if welcomeState is "new" or welcomeState is "seen" then
			try
				set reply to button returned of (display dialog (msg & return & return & (my ui("처음 사용자 안내에서 Windows VM과 공유 폴더를 연결한 뒤 Finder에서 문서를 다시 열어 주세요.", ¬
						"Open Getting Started to connect your Windows VM and shared folder, then reopen the document in Finder."))) ¬
					with title (my ui("문서를 열려면 Windows 연결이 필요해요", "Connect Windows to open this document")) ¬
					buttons {(my ui("닫기", "Close")), (my ui("처음 사용자 안내 열기", "Open Getting Started"))} default button 2 cancel button 1)
				if reply is (my ui("처음 사용자 안내 열기", "Open Getting Started")) then my showWelcomeGuide()
			on error guideError number guideNumber
				if guideNumber is not -128 then display alert (my ui("처음 사용자 안내를 열 수 없어요", "Couldn’t open Getting Started")) message guideError ¬
					buttons {(my ui("확인", "OK"))} default button 1
			end try
		else
			display alert (my ui("문서를 열 수 없어요", "Couldn’t open the document")) message msg buttons {(my ui("확인", "OK"))} default button 1
		end if
	end try
	return false
end dispatchDocs

on largeFileMenu()
	set streamLabel to (my ui("Parallex 스트리밍 (기본값)", "Parallex streaming (default)"))
	set windowsLabel to (my ui("Windows 기본 전송", "Windows shared drive"))
	set transferMode to my manage({"large-file-mode"})
	if transferMode is "stream" then
		set currentLabel to streamLabel
	else if transferMode is "windows" then
		set currentLabel to windowsLabel
	else
		error (my ui("저장된 대용량 파일 전송 방식을 확인할 수 없어요.", "Couldn’t read the saved large file transfer preference."))
	end if
	set picked to choose from list {streamLabel, windowsLabel} default items {currentLabel} ¬
		with title (my ui("대용량 파일 전송 방식", "Large file transfers")) ¬
		with prompt ((my uiValue("현재 방식은 ‘%@’입니다.", "Currently using “%@”.", currentLabel)) & return & (my ui("50 MB를 넘는 문서를 열거나 저장할 때 사용할 방식을 선택하세요.", "Choose how to transfer documents over 50 MB when opening or saving them."))) ¬
		OK button name (my ui("선택", "Choose")) cancel button name (my ui("닫기", "Close"))
	if picked is false then error number -128
	if item 1 of picked is streamLabel then
		my manage({"large-file-mode", "stream"})
		display dialog (my ui("50 MB를 넘는 문서는 Parallex 스트리밍으로 전송합니다.", "Documents over 50 MB will use Parallex streaming.")) buttons {(my ui("확인", "OK"))} default button 1
		return
	end if
	set limitText to ""
	set primaryButton to (my ui("설정 파일 준비", "Prepare setup script"))
	try
		set limitBytes to my manage({"large-file-limit"})
		set limitText to (my uiValue("Windows에 등록된 파일 한도는 %@ MB입니다.", "The current Windows file limit is %@ MB.", (limitBytes as real) / 1000000)) & return & return
		if (limitBytes as real) > 50000000 then set primaryButton to (my ui("Windows 방식 적용", "Use Windows transfer"))
	end try
	set choice to button returned of (display dialog (limitText & (my ui("처음 설정하려면 ‘설정 파일 준비’를 선택하세요. 이미 한도를 높이고 Windows를 재시작했다면 ‘Windows 방식 적용’을 선택하세요.", ¬
			"Choose “Prepare setup script” to set up the shared drive. If you have already raised the limit and restarted Windows, choose “Use Windows transfer.”"))) ¬
		with title windowsLabel ¬
		buttons {(my ui("취소", "Cancel")), (my ui("설정 파일 준비", "Prepare setup script")), (my ui("Windows 방식 적용", "Use Windows transfer"))} default button primaryButton cancel button 1)
	if choice is (my ui("Windows 방식 적용", "Use Windows transfer")) then
		try
			my manage({"large-file-mode", "windows"})
		on error msg number n
			if n is -128 then error number -128
			set nextAction to button returned of (display dialog msg ¬
				with title (my ui("Windows 기본 전송을 적용할 수 없어요", "Couldn’t enable Windows transfer")) ¬
				buttons {(my ui("닫기", "Close")), (my ui("설정 파일 준비", "Prepare setup script"))} default button 1 cancel button 1)
			if nextAction is (my ui("설정 파일 준비", "Prepare setup script")) then my prepareLargeFileScript()
			return
		end try
		display dialog (my ui("50 MB를 넘는 문서는 Windows 공유 드라이브로 전송합니다.", "Documents over 50 MB will use the Windows shared drive.")) ¬
			buttons {(my ui("확인", "OK"))} default button 1
	else
		my prepareLargeFileScript()
	end if
end largeFileMenu

on prepareLargeFileScript()
	set scriptPath to my manage({"large-file-script"})
	set steps to (my ui("1. Windows 탐색기에서 공유 드라이브(보통 Z:)를 열고 Parallex-Set-WebDAV-Limit.cmd를 Windows 바탕 화면으로 복사하세요.", ¬
			"1. In Windows File Explorer, open the shared drive (usually Z:) and copy Parallex-Set-WebDAV-Limit.cmd to the Windows desktop.")) & return & return & ¬
		(my ui("2. 바탕 화면의 파일을 우클릭해 ‘관리자 권한으로 실행’을 선택하고 권한 요청을 승인하세요. 파일 한도를 최소 1 GB(1,000,000,000바이트)로 설정해요.", ¬
			"2. Right-click the file on the desktop, choose “Run as administrator,” and approve the request. This raises the file limit to at least 1 GB (1,000,000,000 bytes).")) & return & return & ¬
		(my ui("3. 완료 메시지를 확인한 뒤 열린 공유 문서를 저장하고 닫으세요. Windows를 직접 재시작한 다음 맥의 이 메뉴에서 ‘Windows 기본 전송’ → ‘Windows 방식 적용’을 선택하세요.", ¬
			"3. After the script finishes, save and close any open shared documents. Restart Windows, then return to this menu on your Mac and choose “Windows shared drive” → “Use Windows transfer.”"))
	set picked to button returned of (display dialog steps ¬
		with title (my ui("공유 폴더에 설정 파일을 준비했어요", "Setup script ready in the shared folder")) ¬
		buttons {(my ui("Finder에서 보기", "Show in Finder")), (my ui("확인", "OK"))} default button 2)
	if picked is (my ui("Finder에서 보기", "Show in Finder")) then do shell script "/usr/bin/open -R " & quoted form of scriptPath
end prepareLargeFileScript

on snapshotMenu()
	set taskName to choose from list {(my ui("현재 상태 저장", "Save a snapshot")), (my ui("복구 지점으로 복원", "Restore a snapshot"))} ¬
		with title (my ui("VM 복구 지점", "VM snapshots")) ¬
		with prompt (my ui("Windows와 설치된 프로그램의 상태를 관리합니다.", "Save or restore Windows and its installed applications.")) ¬
		OK button name (my ui("선택", "Choose")) cancel button name (my ui("취소", "Cancel"))
	if taskName is false then error number -128
	if item 1 of taskName is (my ui("현재 상태 저장", "Save a snapshot")) then
		set labelText to text returned of (display dialog (my ui("복구 지점 이름", "Name this snapshot")) ¬
			default answer (my ui("Windows 업데이트 전", "Before Windows Update")) ¬
			buttons {(my ui("취소", "Cancel")), (my ui("저장", "Save"))} default button 2 cancel button 1)
		if labelText is "" then error number -128
		with timeout of 1800 seconds
			my manage({"snapshot-create", labelText})
		end timeout
		display dialog (my ui("복구 지점을 저장했어요.", "Snapshot saved.")) buttons {(my ui("확인", "OK"))}
	else
		set rows to my manage({"snapshot-list"})
		if rows is "" then
			display dialog (my ui("저장된 복구 지점이 없어요.", "No snapshots have been saved.")) buttons {(my ui("확인", "OK"))}
			return
		end if
		set picked to choose from list (paragraphs of rows) ¬
			with title (my ui("복원할 VM 상태", "Choose a snapshot to restore")) ¬
			OK button name (my ui("선택", "Choose")) cancel button name (my ui("취소", "Cancel"))
		if picked is false then error number -128
		display dialog (my ui("선택한 상태로 Windows를 되돌립니다. 이후 Windows 안에서 바꾼 내용은 사라질 수 있어요. 열린 문서를 먼저 저장하고 닫아 주세요.", ¬
				"Restoring this snapshot can discard changes made in Windows since it was taken. Save and close open documents before continuing.")) ¬
			buttons {(my ui("취소", "Cancel")), (my ui("이 상태로 복원", "Restore snapshot"))} default button 1 cancel button 1 with icon caution
		with timeout of 1800 seconds
			my manage({"snapshot-restore", text 1 thru 36 of (item 1 of picked)})
		end timeout
		display dialog (my ui("복원이 완료됐어요.", "Snapshot restored.")) buttons {(my ui("확인", "OK"))}
	end if
end snapshotMenu

on canCreateWindowsVM()
	set utmExecutable to "UTM.app/Contents/MacOS/utmctl"
	set homePath to POSIX path of (path to home folder)
	repeat with appFolder in {"/Applications/", homePath & "Applications/"}
		try
			set executablePath to (contents of appFolder) & utmExecutable
			set installedUTM to POSIX file executablePath as alias
			return true
		end try
	end repeat
	set reply to button returned of (display dialog (my ui("VM을 만들려면 먼저 UTM을 다운로드하고 응용 프로그램 폴더에 설치하세요. 설치한 뒤 안내에서 VM 만들기를 다시 선택하세요.", ¬
			"Download UTM and install it in Applications. Then return to Getting Started and choose Create a VM.")) ¬
		with title (my ui("UTM 설치", "Install UTM")) ¬
		buttons {(my ui("취소", "Cancel")), (my ui("UTM 다운로드 열기", "Download UTM"))} default button 2 cancel button 1)
	if reply is (my ui("UTM 다운로드 열기", "Download UTM")) then do shell script "/usr/bin/open https://getutm.app/"
	return false
end canCreateWindowsVM

on createWindowsVM()
	if not my canCreateWindowsVM() then error number -128
	set media to choose file with prompt (my ui("Windows 11 ARM64 설치 ISO 선택", "Choose the Windows 11 Arm64 installation ISO")) of type {"iso"}
	set shareDir to choose folder with prompt (my ui("Windows와 연결할 맥 폴더 선택", "Choose a Mac folder to share with Windows"))
	set labelText to text returned of (display dialog (my ui("새 Windows VM과 공유 폴더를 Parallex에 연결합니다. VM 이름을 입력해 주세요.", ¬
			"Enter a name for your new Windows VM. Parallex will connect the VM and its shared folder.")) ¬
		default answer "Parallex Windows" ¬
		buttons {(my ui("취소", "Cancel")), (my ui("만들기", "Create"))} default button 2 cancel button 1)
	with timeout of 600 seconds
		set duplicateError to my ui("같은 이름의 VM이 이미 있어요. 기존 VM을 연결하거나 새 이름을 지정해 주세요.", "A VM with this name already exists. Connect the existing VM or choose a new name.")
		set shareError to my uiValue("VM ‘%@’을 만들었어요. UTM에서 공유 폴더를 연결해 주세요.", "Created VM “%@”. Connect its shared folder in UTM.", labelText)
		set machineID to do shell script "/usr/bin/osascript " & quoted form of my resourcePath("create-vm.applescript") & " " & quoted form of labelText & " " & quoted form of POSIX path of media & " " & quoted form of POSIX path of shareDir & " " & quoted form of duplicateError & " " & quoted form of shareError
		my bridge({"connect", machineID, POSIX path of shareDir})
		do shell script "/usr/bin/osascript " & quoted form of my resourcePath("boot-installer.applescript") & " " & quoted form of machineID
	end timeout
	display dialog (my ui("Windows 설치 화면에서 설치와 로그인을 마친 뒤 게스트 도구를 설치하세요.", "Complete Windows setup, sign in, then install the guest tools.")) buttons {(my ui("확인", "OK"))}
end createWindowsVM

on attachGuestTools(startIfNeeded)
	if startIfNeeded then
		set machineID to my bridge({"start"})
	else
		set machineID to my bridge({"manual-vm"})
	end if
	my performUTMAction("guest-tools", machineID)
	display dialog (my ui("Windows에서 게스트 도구 설치 디스크를 열어 설치하고 재시작하세요.", ¬
			"In Windows, open the guest tools disc, run the installer, then restart Windows.")) ¬
		buttons {(my ui("확인", "OK"))}
end attachGuestTools

on installDocumentHelpers()
	with timeout of 180 seconds
		my manage({"setup"})
	end timeout
	display dialog (my ui("Windows 문서 도우미를 설치했어요. Finder에서 문서를 선택하고 ‘다음으로 열기’에서 Parallex를 선택하세요.", ¬
			"The Windows document helpers are installed. In Finder, choose a document, then choose Open With → Parallex.")) ¬
		buttons {(my ui("확인", "OK"))}
end installDocumentHelpers

on setupMenu()
	my resourceCommand("power.rb", {"manual"})
	repeat
		try
			set summaryText to my manage({"diagnostics"})
		on error explanation
			set summaryText to explanation
		end try
		set steps to {(my ui("Windows 11 ARM 다운로드", "Download Windows 11 for Arm")), ¬
			(my ui("설치 ISO로 VM 만들기", "Create a VM from an ISO")), ¬
			(my ui("게스트 도구 설치 디스크 연결", "Mount the guest tools disc")), ¬
			(my ui("문서 도우미 설치 및 갱신", "Install or update document helpers")), ¬
			(my ui("첫 문서 열기", "Open your first document")), ¬
			(my ui("UTM 다운로드", "Download UTM")), ¬
			(my ui("상태 새로 고침", "Refresh status"))}
		set picked to choose from list steps ¬
			with title (my ui("Windows 설치 도우미", "Windows Setup Assistant")) ¬
			with prompt summaryText ¬
			OK button name (my ui("실행", "Run")) cancel button name (my ui("닫기", "Close"))
		if picked is false then return
		set choice to item 1 of picked
		try
			if choice is item 1 of steps then
				open location "https://www.microsoft.com/software-download/windows11arm64"
			else if choice is item 2 of steps then
				my createWindowsVM()
			else if choice is item 3 of steps then
				my attachGuestTools(false)
			else if choice is item 4 of steps then
				my installDocumentHelpers()
			else if choice is item 6 of steps then
				open location "https://getutm.app/"
			else if choice is item 5 of steps then
				my chooseOfficeDocuments()
				return
			end if
		on error msg number n
			if n is not -128 then display alert (my ui("설치를 진행할 수 없어요", "Couldn’t continue setup")) message msg buttons {(my ui("확인", "OK"))} default button 1
		end try
	end repeat
end setupMenu

on open location route
	try
		if route is "parallex://app/hwp" then
			my manage({"blank"})
		else if route is "parallex://app/word" then
			my manage({"office-draft", "word"})
		else if route is "parallex://app/excel" then
			my manage({"office-draft", "excel"})
		else if route is "parallex://app/powerpoint" then
			my manage({"office-draft", "powerpoint"})
		end if
	on error msg
		my refreshLanguage()
		display alert (my ui("Windows 앱을 열 수 없어요", "Couldn’t open the Windows app")) message msg buttons {(my ui("확인", "OK"))} default button 1
	end try
end open location

on performGuideAction(action)
	my refreshLanguage()
	try
		considering case
			if action is "create-vm" then
				my createWindowsVM()
			else if action is "connect-vm" then
				my connectWindowsVM()
			else if action is "show-windows" then
				my showWindowsWindow(true)
			else if action is "guest-tools" then
				my attachGuestTools(true)
			else if action is "install-helpers" then
				my installDocumentHelpers()
			else if action is "open-document" then
				if not my chooseOfficeDocuments() then return "failed"
			else if action is "menu" then
				my manage({"welcome-dismiss"})
				my showControlPanel()
			else
				error (my ui("지원하지 않는 안내 단계예요.", "This guide step is unavailable."))
			end if
		end considering
		return "done"
	on error msg number n
		if n is -128 then return "cancelled"
		display alert (my ui("안내 단계를 진행할 수 없어요", "Couldn’t complete this step")) message msg buttons {(my ui("확인", "OK"))} default button 1
		return "failed"
	end try
end performGuideAction
