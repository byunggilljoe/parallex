on run argv
	set vmName to item 1 of argv
	set installDisk to POSIX file (item 2 of argv) as alias
	set shareFolder to POSIX file (item 3 of argv) as alias
	set duplicateError to item 4 of argv
	set shareError to item 5 of argv
	try
		set utmPath to POSIX path of ("/Applications/UTM.app" as POSIX file as alias)
	on error
		set utmPath to POSIX path of (path to home folder) & "Applications/UTM.app"
	end try
	do shell script "/usr/bin/open -g -a " & quoted form of utmPath
	using terms from application id "com.utmapp.UTM"
	tell application utmPath
		launch
		if exists virtual machine named vmName then error duplicateError
		set diskList to {{removable:true, interface:USB, source:installDisk}, {removable:false, interface:NVMe, guest size:65536}, {removable:true, interface:USB}}
		set processorCount to 4
		set guestConfig to {name:vmName, architecture:"aarch64", machine:"virt", memory:6144, cpu cores:processorCount, hypervisor:true, uefi:true, tpm:true, rtc local time:true, directory share mode:WebDAV, drives:diskList, displays:{{hardware:"virtio-ramfb", dynamic resolution:true}}, network interfaces:{{hardware:"virtio-net-pci", mode:shared}}}
		set freshVM to make new virtual machine with properties {backend:qemu, configuration:guestConfig}
		try
			update registry freshVM with {shareFolder}
		on error errText
			error (shareError & " " & errText)
		end try
		return id of freshVM
	end tell
	end using terms from
end run
