-- Called once immediately after creating a fresh VM with a Windows ARM64 ISO.
on run argv
	set vmID to item 1 of argv
	try
		set utmPath to POSIX path of ("/Applications/UTM.app" as POSIX file as alias)
	on error
		set utmPath to POSIX path of (path to home folder) & "Applications/UTM.app"
	end try
	do shell script "/usr/bin/open -g -a " & quoted form of utmPath
	using terms from application id "com.utmapp.UTM"
		tell application utmPath
			set targetVM to virtual machine id vmID
			start targetVM
			-- The boot DVD offers a short keypress window before it drops to the EFI shell.
			repeat 18 times
				delay 0.35
				try
					input scan code targetVM codes {57, 185}
				end try
			end repeat
		end tell
	end using terms from
end run
