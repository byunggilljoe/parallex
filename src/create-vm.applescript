on run argv
	set vmName to item 1 of argv
	set installDisk to POSIX file (item 2 of argv) as alias
	set shareFolder to POSIX file (item 3 of argv) as alias
	set useKorean to true
	if (count argv) ≥ 4 then set useKorean to (item 4 of argv is "ko")
	try
		set utmPath to POSIX path of ("/Applications/UTM.app" as POSIX file as alias)
	on error
		set utmPath to POSIX path of (path to home folder) & "Applications/UTM.app"
	end try
	do shell script "/usr/bin/open -g -a " & quoted form of utmPath
	using terms from application id "com.utmapp.UTM"
	tell application utmPath
		launch
		if exists virtual machine named vmName then
			if useKorean then error "같은 이름의 VM이 이미 있어요. 기존 VM을 연결하거나 새 이름을 지정해 주세요."
			error "A VM with this name already exists. Connect the existing VM or choose a new name."
		end if
		set diskList to {{removable:true, interface:USB, source:installDisk}, {removable:false, interface:NVMe, guest size:65536}, {removable:true, interface:USB}}
		set processorCount to 4
		set guestConfig to {name:vmName, architecture:"aarch64", machine:"virt", memory:6144, cpu cores:processorCount, hypervisor:true, uefi:true, tpm:true, rtc local time:true, directory share mode:WebDAV, drives:diskList, displays:{{hardware:"virtio-ramfb", dynamic resolution:true}}, network interfaces:{{hardware:"virtio-net-pci", mode:shared}}}
		set freshVM to make new virtual machine with properties {backend:qemu, configuration:guestConfig}
		try
			update registry freshVM with {shareFolder}
		on error errText
			if useKorean then error ("VM " & vmName & "은 생성됐어요. UTM에서 공유 폴더를 연결해 주세요. " & errText)
			error ("Created VM “" & vmName & "”. Connect its shared folder in UTM. " & errText)
		end try
		return id of freshVM
	end tell
	end using terms from
end run
