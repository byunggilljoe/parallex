property panelResources : missing value

on resourcePath(fileName)
	if my panelResources is not missing value then return (my panelResources) & "/" & fileName
	return POSIX path of (path to resource fileName)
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
			else if action is "vm-status" then
				set stateMessage to my windowsStatusMessage(my bridge({"status"}))
				set powerMessage to my resourceCommand("power.rb", {"status"})
				if powerMessage is not "" then set stateMessage to stateMessage & return & return & powerMessage
				display dialog stateMessage with title "Windows 상태" buttons {"확인"} default button "확인"
			else if action is "shutdown-windows" then
				display dialog "열어 둔 Windows 문서를 저장한 뒤 종료해 주세요." with title "Windows를 종료할까요?" buttons {"취소", "종료 요청"} default button "취소" cancel button "취소"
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
				display dialog ("Windows 기본 프린터를 설정했어요. " & newPrinter) buttons {"확인"}
			else if action is "install-helpers" then
				my manage({"install-launchers"})
				display dialog "맥 응용 프로그램에 한글, Word, Excel, PowerPoint의 Windows 실행기를 추가했어요. Spotlight에서 이름을 검색하거나 Dock에 보관하세요." buttons {"확인"}
			else if action is "helper-files" then
				do shell script "/usr/bin/open " & quoted form of my resourcePath("windows")
			else if action is "install-guide" then
				do shell script "/usr/bin/open -a TextEdit " & quoted form of my resourcePath("README.md")
			else
				return "failed"
			end if
		end considering
		return "done"
	on error msg number n
		if n is -128 then return "cancelled"
		display alert "작업을 완료할 수 없어요" message msg
		return "failed"
	end try
end performHomeAction

on windowsStatusMessage(vmState)
	if vmState is "started" then return "Windows가 실행 중이에요."
	if vmState is "starting" then return "Windows를 시작하고 있어요."
	if vmState is "stopped" then return "Windows가 꺼져 있어요."
	if vmState is "stopping" then return "Windows를 종료하고 있어요."
	if vmState is "paused" then return "Windows가 일시 정지되어 있어요."
	if vmState is "pausing" then return "Windows를 일시 정지하고 있어요."
	if vmState is "resuming" then return "일시 정지했던 Windows를 다시 실행하고 있어요."
	if vmState is "" then return "UTM에서 상태 정보를 보내지 않았어요. 잠시 후 다시 확인해 주세요."
	return "UTM에서 알려 준 Windows 상태는 ‘" & vmState & "’입니다."
end windowsStatusMessage

on connectPrinter()
	set printers to my manage({"printers"})
	if printers is "" then
		display dialog "맥에 등록된 프린터가 없어요. 시스템 설정의 프린터 및 스캐너에서 사용할 프린터를 추가해 주세요." buttons {"확인"}
		return
	end if
	set picked to choose from list (paragraphs of printers) with title "Windows에 연결할 맥 프린터" with prompt "USB·Bonjour 프린터는 맥의 프린터 공유를 켜 주세요. 기본 프린터는 앱 메뉴에서 별도로 지정할 수 있어요."
	if picked is false then error number -128
	my manage({"connect-printer", item 1 of picked})
	display dialog "Windows 인쇄 창에서 연결한 Parallex 프린터를 선택할 수 있어요." buttons {"확인"}
end connectPrinter

on connectWindowsVM()
	set rows to my bridge({"list"})
	if rows is "" then error "UTM에 연결할 Windows 가상 머신이 없어요. 처음 사용자 안내에서 Windows VM을 만들어 주세요."
	set vm to choose from list (paragraphs of rows) with prompt "Windows 가상 머신 선택"
	if vm is false then error number -128
	set folderPath to POSIX path of (choose folder with prompt "UTM에 읽기·쓰기로 공유한 맥 폴더 선택")
	my bridge({"connect", text 1 thru 36 of (item 1 of vm), folderPath})
	display dialog "VM과 공유 폴더를 연결했어요. Windows에 로그인한 뒤 문서 도우미를 설치하세요." buttons {"확인"}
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
	set utmSource to read (POSIX file (my resourcePath("utm-action.applescript"))) as «class utf8»
	return run script utmSource with parameters {actionName, vmID}
end performUTMAction

on chooseOfficeDocuments()
	return my dispatchDocs(choose file with prompt "Windows에서 열 한글, Word, Excel 또는 PowerPoint 문서 선택" with multiple selections allowed)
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
		set welcomeState to ""
		try
			set welcomeState to my manage({"welcome-state"})
		end try
		if welcomeState is "new" or welcomeState is "seen" then
			try
				set reply to button returned of (display dialog (msg & return & return & "처음 사용자 안내에서 Windows VM과 공유 폴더를 연결한 뒤 Finder에서 문서를 다시 열어 주세요.") with title "문서를 열려면 Windows 연결이 필요해요" buttons {"닫기", "처음 사용자 안내 열기"} default button "처음 사용자 안내 열기" cancel button "닫기")
				if reply is "처음 사용자 안내 열기" then my showWelcomeGuide()
			on error guideError number guideNumber
				if guideNumber is not -128 then display alert "처음 사용자 안내를 열 수 없어요" message guideError
			end try
		else
			display alert "문서를 열 수 없어요" message msg
		end if
	end try
	return false
end dispatchDocs

on largeFileMenu()
	set streamLabel to "Parallex 스트리밍 (기본값)"
	set windowsLabel to "Windows 기본 전송"
	set transferMode to my manage({"large-file-mode"})
	if transferMode is "stream" then
		set currentLabel to streamLabel
	else if transferMode is "windows" then
		set currentLabel to windowsLabel
	else
		error "저장된 대용량 파일 전송 방식을 확인할 수 없어요."
	end if
	set picked to choose from list {streamLabel, windowsLabel} default items {currentLabel} with title "대용량 파일 전송 방식" with prompt ("현재 방식은 ‘" & currentLabel & "’입니다." & return & "50 MB를 넘는 문서를 열거나 저장할 때 사용할 방식을 선택하세요.") OK button name "선택" cancel button name "닫기"
	if picked is false then error number -128
	if item 1 of picked is streamLabel then
		my manage({"large-file-mode", "stream"})
		display dialog "50 MB를 넘는 문서는 Parallex 스트리밍으로 전송합니다." buttons {"확인"} default button "확인"
		return
	end if
	set limitText to ""
	set primaryButton to "설정 파일 준비"
	try
		set limitBytes to my manage({"large-file-limit"})
		set limitText to "Windows에 등록된 파일 한도는 " & ((limitBytes as real) / 1000000) & " MB입니다." & return & return
		if (limitBytes as real) > 50000000 then set primaryButton to "Windows 방식 적용"
	end try
	set choice to button returned of (display dialog (limitText & "처음 설정하려면 ‘설정 파일 준비’를 선택하세요. 이미 한도를 높이고 Windows를 재시작했다면 ‘Windows 방식 적용’을 선택하세요.") with title windowsLabel buttons {"취소", "설정 파일 준비", "Windows 방식 적용"} default button primaryButton cancel button "취소")
	if choice is "Windows 방식 적용" then
		try
			my manage({"large-file-mode", "windows"})
		on error msg number n
			if n is -128 then error number -128
			set nextAction to button returned of (display dialog msg with title "Windows 기본 전송을 적용할 수 없어요" buttons {"닫기", "설정 파일 준비"} default button "닫기" cancel button "닫기")
			if nextAction is "설정 파일 준비" then my prepareLargeFileScript()
			return
		end try
		display dialog "50 MB를 넘는 문서는 Windows 공유 드라이브로 전송합니다." buttons {"확인"} default button "확인"
	else
		my prepareLargeFileScript()
	end if
end largeFileMenu

on prepareLargeFileScript()
	set scriptPath to my manage({"large-file-script"})
	set steps to "1. Windows 탐색기에서 공유 드라이브(보통 Z:)를 열고 Parallex-Set-WebDAV-Limit.cmd를 Windows 바탕 화면으로 복사하세요." & return & return & "2. 바탕 화면의 파일을 우클릭해 ‘관리자 권한으로 실행’을 선택하고 권한 요청을 승인하세요. 파일 한도를 최소 1 GB(1,000,000,000바이트)로 설정해요." & return & return & "3. 완료 메시지를 확인한 뒤 열린 공유 문서를 저장하고 닫으세요. Windows를 직접 재시작한 다음 맥의 이 메뉴에서 ‘Windows 기본 전송’ → ‘Windows 방식 적용’을 선택하세요."
	set picked to button returned of (display dialog steps with title "공유 폴더에 설정 파일을 준비했어요" buttons {"Finder에서 보기", "확인"} default button "확인")
	if picked is "Finder에서 보기" then do shell script "/usr/bin/open -R " & quoted form of scriptPath
end prepareLargeFileScript

on snapshotMenu()
	set taskName to choose from list {"현재 상태 저장", "복구 지점으로 복원"} with title "VM 복구 지점" with prompt "Windows와 설치된 프로그램의 상태를 관리합니다."
	if taskName is false then error number -128
	if item 1 of taskName is "현재 상태 저장" then
		set labelText to text returned of (display dialog "복구 지점 이름" default answer "Windows 업데이트 전" buttons {"취소", "저장"} default button "저장")
		if labelText is "" then error number -128
		with timeout of 1800 seconds
			my manage({"snapshot-create", labelText})
		end timeout
		display dialog "복구 지점을 저장했어요." buttons {"확인"}
	else
		set rows to my manage({"snapshot-list"})
		if rows is "" then
			display dialog "저장된 복구 지점이 없어요." buttons {"확인"}
			return
		end if
		set picked to choose from list (paragraphs of rows) with title "복원할 VM 상태"
		if picked is false then error number -128
		display dialog "선택한 상태로 Windows를 되돌립니다. 이후 Windows 안에서 바꾼 내용은 사라질 수 있어요. 열린 문서를 먼저 저장하고 닫아 주세요." buttons {"취소", "이 상태로 복원"} default button "취소" cancel button "취소" with icon caution
		with timeout of 1800 seconds
			my manage({"snapshot-restore", text 1 thru 36 of (item 1 of picked)})
		end timeout
		display dialog "복원이 완료됐어요." buttons {"확인"}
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
	set reply to button returned of (display dialog "VM을 만들려면 먼저 UTM을 다운로드하고 응용 프로그램 폴더에 설치하세요. 설치한 뒤 안내에서 VM 만들기를 다시 선택하세요." with title "UTM 설치" buttons {"취소", "UTM 다운로드 열기"} default button "UTM 다운로드 열기" cancel button "취소")
	if reply is "UTM 다운로드 열기" then do shell script "/usr/bin/open https://getutm.app/"
	return false
end canCreateWindowsVM

on createWindowsVM()
	if not my canCreateWindowsVM() then error number -128
	set media to choose file with prompt "Windows 11 ARM64 설치 ISO 선택" of type {"iso"}
	set shareDir to choose folder with prompt "Windows와 연결할 맥 폴더 선택"
	set labelText to text returned of (display dialog "새 Windows VM과 공유 폴더를 Parallex에 연결합니다. VM 이름을 입력해 주세요." default answer "Parallex Windows" buttons {"취소", "만들기"} default button "만들기")
	with timeout of 600 seconds
		set machineID to do shell script "/usr/bin/osascript " & quoted form of my resourcePath("create-vm.applescript") & " " & quoted form of labelText & " " & quoted form of POSIX path of media & " " & quoted form of POSIX path of shareDir
		my bridge({"connect", machineID, POSIX path of shareDir})
		do shell script "/usr/bin/osascript " & quoted form of my resourcePath("boot-installer.applescript") & " " & quoted form of machineID
	end timeout
	display dialog "Windows 설치 화면에서 설치와 로그인을 마친 뒤 게스트 도구를 설치하세요." buttons {"확인"}
end createWindowsVM

on attachGuestTools(startIfNeeded)
	if startIfNeeded then
		set machineID to my bridge({"start"})
	else
		set machineID to my bridge({"manual-vm"})
	end if
	my performUTMAction("guest-tools", machineID)
	display dialog "Windows에서 게스트 도구 설치 디스크를 열어 설치하고 재시작하세요." buttons {"확인"}
end attachGuestTools

on installDocumentHelpers()
	with timeout of 180 seconds
		my manage({"setup"})
	end timeout
	display dialog "Windows 문서 도우미를 설치했어요. Finder에서 문서를 선택하고 ‘다음으로 열기’에서 Parallex를 선택하세요." buttons {"확인"}
end installDocumentHelpers

on setupMenu()
	my resourceCommand("power.rb", {"manual"})
	repeat
		try
			set summaryText to my manage({"diagnostics"})
		on error explanation
			set summaryText to explanation
		end try
		set steps to {"Windows 11 ARM 다운로드", "설치 ISO로 VM 만들기", "게스트 도구 설치 디스크 연결", "문서 도우미 설치 및 갱신", "첫 문서 열기", "UTM 다운로드", "상태 새로 고침"}
		set picked to choose from list steps with title "Windows 설치 도우미" with prompt summaryText OK button name "실행" cancel button name "닫기"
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
			if n is not -128 then display alert "설치를 진행할 수 없어요" message msg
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
		display alert "Windows 앱을 열 수 없어요" message msg
	end try
end open location

on performGuideAction(action)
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
				error "지원하지 않는 안내 단계예요."
			end if
		end considering
		return "done"
	on error msg number n
		if n is -128 then return "cancelled"
		display alert "안내 단계를 진행할 수 없어요" message msg
		return "failed"
	end try
end performGuideAction
