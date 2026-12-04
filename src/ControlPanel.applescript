-- Route app launches without delaying document opens received from Finder.
on run
	set bundlePath to POSIX path of (path to me)
	set resourcesDir to do shell script "/usr/bin/dirname " & quoted form of bundlePath
	set welcomeState to do shell script "/usr/bin/ruby " & quoted form of (resourcesDir & "/management.rb") & " welcome-state"
	if welcomeState is "new" then
		set destination to "ParallexGuide.app"
	else
		set destination to "ParallexHome.app"
	end if
	do shell script "/usr/bin/open " & quoted form of (resourcesDir & "/" & destination)
end run
