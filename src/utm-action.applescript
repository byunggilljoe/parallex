-- Load UTM's scripting dictionary when a user requests a VM action.
on run argv
	set {actionName, vmID} to argv
	if actionName is not in {"show", "minimize", "guest-tools"} then error "Unknown UTM action."
	tell application id "com.utmapp.UTM"
		if actionName is "guest-tools" then
			install guest tools virtual machine id vmID
		else
			set vmName to name of (virtual machine id vmID)
			if exists window vmName then
				if actionName is "minimize" then
					set miniaturized of window vmName to true
				else
					set miniaturized of window vmName to false
					set index of window vmName to 1
				end if
			end if
			if actionName is "show" then activate
		end if
	end tell
end run
